SELECT
    {{ dbt_utils.generate_surrogate_key(['attribute_name']) }} AS attribute_key,
    attribute_name,
    flag_column
FROM {{ ref('attribute_list') }}