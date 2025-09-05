-- Description: Validates that every account in dim_accounts has a corresponding
-- creation record with proper created_at timestamp and ACTIVE initial status.
-- Critical because accounts without creation records indicate missing source data.

with accounts_agg as (
    select 
        account_id_hashed,
        count(*) as total_records,
        min(effective_from) as earliest_record,
        countif(account_status = 'ACTIVE') as active_records,
        min(created_at) as created_at
    from {{ ref('dim_accounts_scd2') }}
    group by account_id_hashed
),

accounts_without_creation as (
    select *
    from accounts_agg
    where created_at is null
       or active_records = 0
)

select * 
from accounts_without_creation
