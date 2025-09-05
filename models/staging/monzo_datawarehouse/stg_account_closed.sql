with source as (
    select * from {{ source('raw_data', 'account_closed') }}
),

renamed as (
    select
        account_id_hashed,
        closed_ts as closed_timestamp,
        cast(closed_ts as date) as closed_date

    from source
    qualify row_number() over (partition by account_id_hashed order by closed_ts desc) = 1
)

select * from renamed