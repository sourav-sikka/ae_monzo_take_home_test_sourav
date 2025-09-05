with source as (
    select * from {{ source('raw_data', 'account_transactions') }}
),

renamed as (
    select
        account_id_hashed,
        date as transaction_date,
        transactions_num as transaction_count

    from source
)

select * from renamed