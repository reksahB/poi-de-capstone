WITH days as (
    SELECT
        DATEADD(DAY,ROW_NUMBER() OVER(ORDER BY SEQ4())-1,'2024-01-01'::DATE) AS calendar_date_value
    FROM TABLE(GENERATOR(ROWCOUNT =>2557))
)
SELECT
    calendar_date_value AS calendar_date,
    TO_CHAR(calendar_date_value,'YYYYMMDD')::INT AS date_key,
    MONTHNAME(calendar_date_value) AS month_name,
    YEAR(calendar_date_value) AS year_Number,
    MONTH(calendar_date_value) AS month_number,
    DAYNAME(calendar_date_value) AS day_name,
    DAYNAME(calendar_date_value) IN ('Sat', 'Sun') AS is_weekend
FROM days