SELECT DISTINCT
    {{ dbt_utils.generate_surrogate_key(['country_code']) }} AS market_key,
    country_code AS market_code,
    country_name
FROM {{ ref('country_state_ref') }}