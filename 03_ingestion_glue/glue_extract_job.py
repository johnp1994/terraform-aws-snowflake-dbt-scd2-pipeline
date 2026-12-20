import io
import json
import sys
from datetime import datetime, timezone
from typing import Optional
from urllib.parse import urlparse

import boto3
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq
import pymysql
from awsglue.utils import getResolvedOptions

args = getResolvedOptions(
    sys.argv,
    ["AWS_REGION", "GLUE_CONNECTION_NAME", "S3_DATA_BUCKET", "S3_ERROR_BUCKET"],
)

GLUE_CONNECTION_NAME = args["GLUE_CONNECTION_NAME"]
AWS_REGION = args["AWS_REGION"]
TABLE_NAME = "product"
INCREMENTAL_COL = "updated_at"

S3_DATA_BUCKET = args["S3_DATA_BUCKET"]
S3_OUTPUT_PREFIX = f"data/{TABLE_NAME}/"
CHECKPOINT_KEY = f"checkpoint/{TABLE_NAME}_checkpoint.json"

S3_ERROR_BUCKET = args["S3_ERROR_BUCKET"]
S3_ERROR_PREFIX = f"dq_errors/{TABLE_NAME}/"


def get_s3_client():
    return boto3.client("s3", region_name=AWS_REGION)


def load_checkpoint(s3, bucket: str, key: str) -> dict:
    try:
        obj = s3.get_object(Bucket=bucket, Key=key)
        checkpoint = json.loads(obj["Body"].read().decode("utf-8"))
        print(f"Checkpoint loaded: {checkpoint}")
        return checkpoint
    except Exception:
        print("No checkpoint found - will perform a full load.")
        return {"last_run_time": None}


def save_checkpoint(s3, bucket: str, key: str, run_time: datetime) -> None:
    payload = {
        "last_run_time": run_time.strftime("%Y-%m-%d %H:%M:%S"),
        "updated_at": datetime.now(timezone.utc).isoformat(),
    }
    s3.put_object(
        Bucket=bucket,
        Key=key,
        Body=json.dumps(payload).encode("utf-8"),
        ContentType="application/json",
    )
    print(f"Checkpoint saved: {payload}")


def get_mysql_connection():
    props = boto3.client("glue", region_name=AWS_REGION).get_connection(
        Name=GLUE_CONNECTION_NAME, HidePassword=False
    )["Connection"]["ConnectionProperties"]
    parsed = urlparse(props["JDBC_CONNECTION_URL"][len("jdbc:") :])
    return pymysql.connect(
        host=parsed.hostname,
        port=parsed.port or 3306,
        user=props["USERNAME"],
        password=props["PASSWORD"],
        database=parsed.path.strip("/"),
        connect_timeout=30,
        cursorclass=pymysql.cursors.DictCursor,
    )


def fetch_incremental_data(
    conn, table: str, incremental_col: str, last_run_time: Optional[str]
) -> pd.DataFrame:
    if last_run_time:
        sql = f"SELECT * FROM {table} WHERE {incremental_col} > %(last_run)s ORDER BY {incremental_col}"
        params = {"last_run": last_run_time}
    else:
        sql = f"SELECT * FROM {table} ORDER BY {incremental_col}"
        params = {}
    with conn.cursor() as cursor:
        cursor.execute(sql, params)
        rows = cursor.fetchall()
    return pd.DataFrame(rows)


def run_dq_checks(df: pd.DataFrame) -> tuple[pd.DataFrame, pd.DataFrame]:
    if df.empty:
        return df.copy(), pd.DataFrame(columns=list(df.columns) + ["dq_failure_reasons"])
    reasons = pd.Series([""] * len(df), index=df.index)
    if "unit_price" in df.columns:
        reasons[pd.to_numeric(df["unit_price"], errors="coerce").fillna(0) < 0] += "NEGATIVE_PRICE; "
    if "quantity" in df.columns:
        reasons[pd.to_numeric(df["quantity"], errors="coerce").fillna(0) < 0] += "NEGATIVE_QUANTITY; "
    if "supplier_name" in df.columns:
        mask = df["supplier_name"].isna() | (df["supplier_name"].astype(str).str.strip() == "")
        reasons[mask] += "NULL_SUPPLIER_NAME; "
    bad_mask = reasons.str.strip() != ""
    good_df = df[~bad_mask].copy()
    bad_df = df[bad_mask].copy()
    bad_df["dq_failure_reasons"] = reasons[bad_mask].str.strip()
    return good_df, bad_df


def write_parquet(s3, df: pd.DataFrame, bucket: str, key: str) -> None:
    if df.empty:
        return
    buf = io.BytesIO()
    pq.write_table(pa.Table.from_pandas(df, preserve_index=False), buf, compression="snappy")
    s3.put_object(Bucket=bucket, Key=key, Body=buf.getvalue(), ContentType="application/octet-stream")
    print(f"Written -> s3://{bucket}/{key} ({len(df)} rows)")


def main():
    run_time = datetime.now(timezone.utc)
    s3 = get_s3_client()
    last_run_time = load_checkpoint(s3, S3_DATA_BUCKET, CHECKPOINT_KEY).get("last_run_time")

    conn = get_mysql_connection()
    try:
        raw_df = fetch_incremental_data(conn, TABLE_NAME, INCREMENTAL_COL, last_run_time)
    finally:
        conn.close()

    if raw_df.empty:
        save_checkpoint(s3, S3_DATA_BUCKET, CHECKPOINT_KEY, run_time)
        return

    good_df, bad_df = run_dq_checks(raw_df)
    ts = run_time.strftime("%Y%m%d_%H%M%S")
    write_parquet(s3, good_df, S3_DATA_BUCKET, f"{S3_OUTPUT_PREFIX}{TABLE_NAME}_{ts}.parquet")
    write_parquet(s3, bad_df, S3_ERROR_BUCKET, f"{S3_ERROR_PREFIX}{TABLE_NAME}_errors_{ts}.parquet")
    save_checkpoint(s3, S3_DATA_BUCKET, CHECKPOINT_KEY, run_time)


if __name__ == "__main__":
    main()
