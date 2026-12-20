{% snapshot product_snapshot %}
{{ config(
    target_schema = "SNAPSHOT",
    unique_key = "PRODUCT_ID",
    strategy = "check",
    check_cols = ["PRODUCT_NAME", "PRODUCT_CATEGORY", "PRODUCT_PRICE",
                  "PRODUCT_STOCK_QUANTITY", "PRODUCT_SUPPLIER_NAME"]
) }}
SELECT PRODUCT_ID, PRODUCT_NAME, PRODUCT_CATEGORY, PRODUCT_PRICE,
       PRODUCT_STOCK_QUANTITY, PRODUCT_SUPPLIER_NAME, INSERT_DTS, UPDATE_DTS
FROM {{ ref('product_transformed') }}
{% endsnapshot %}