with source as (
    select * from {{ source('raw_data', 'account_reopened') }}
),

renamed as (
    select
        account_id_hashed,
        reopened_ts as reopened_timestamp,
        cast(reopened_ts as date) as reopened_date

    from source
    qualify row_number() over (partition by account_id_hashed order by reopened_ts desc) = 1
)

select * from renamed