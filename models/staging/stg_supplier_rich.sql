{{ config(materialized='table') }}

SELECT
    b.SUPPLIER,
    b.SUPPLIER_POI_ID,
    b.DELIVERY_ID,
    b.NAME,
    b.NAME_NORMALIZED,
    b.CATEGORY,
    b.LOCALE,
    b.STREET,
    b.CITY,
    b.STATE,
    b.POSTAL_CODE,
    b.COUNTRY_CODE,
    b.LATITUDE_TXT,
    b.LONGITUDE_TXT,
    b.PHONE,
    b.BUSINESS_STATUS,
    b.CLOSED_AT,
    b.REOPEN_AT,
    b.HOURS_STR,
    b.RATING,
    TRY_TO_NUMBER(b.RATING, 10, 2) AS RATING_NUM,
    b.REVIEW_COUNT,
    TRY_TO_NUMBER(b.REVIEW_COUNT, 10, 0) AS REVIEW_COUNT_NUM,
    b.PHOTO_COUNT,
    TRY_TO_NUMBER(b.PHOTO_COUNT, 10, 0) AS PHOTO_COUNT_NUM,
    b.UPDATED_AT,
    b.SOURCE_FILE,
    b.LOAD_TS,
    cm.CATEGORY_ID
FROM {{ ref('stg_supplier_base') }} b
LEFT JOIN {{ ref('category_map') }} AS cm
    ON b.CATEGORY = cm.SUPPLIER_CATEGORY
