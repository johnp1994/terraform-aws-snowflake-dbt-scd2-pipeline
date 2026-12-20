import sys
from urllib.parse import urlparse

import boto3
import pymysql
from awsglue.utils import getResolvedOptions

args = getResolvedOptions(sys.argv, ["AWS_REGION", "GLUE_CONNECTION_NAME"])

props = boto3.client("glue", region_name=args["AWS_REGION"]).get_connection(
    Name=args["GLUE_CONNECTION_NAME"], HidePassword=False
)["Connection"]["ConnectionProperties"]
parsed = urlparse(props["JDBC_CONNECTION_URL"][len("jdbc:") :])

conn = pymysql.connect(
    host=parsed.hostname,
    port=parsed.port or 3306,
    user=props["USERNAME"],
    password=props["PASSWORD"],
    database=parsed.path.strip("/"),
    connect_timeout=10,
)
cursor = conn.cursor()
cursor.execute("SELECT VERSION()")
print("Connected! MySQL version:", cursor.fetchone()[0])
conn.close()
