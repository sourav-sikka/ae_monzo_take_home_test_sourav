with source as (
    select * from {{ source('raw_data', 'account_created') }}
),

renamed as (
    select
        account_id_hashed,
        user_id_hashed,
        account_type,
        created_ts as created_timestamp,
        cast(created_ts as date) as created_date

    from source
    qualify row_number() over (partition by account_id_hashed order by created_ts desc) = 1
)

select * from renamed