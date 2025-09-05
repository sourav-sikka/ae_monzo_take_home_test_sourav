/*
Purpose: Fact table containing daily aggregated transaction activity with point-in-time account context.
Enables analysis of transaction patterns, account lifecycle impact, and customer behavior.

Grain: One record per account per day (where transactions occurred)

Key Features:
- Point-in-time account status lookup using SCD Type 2 dimension
- Running totals and derived metrics for analytical convenience
- Business-friendly flags for common filtering scenarios
- Proper dimensional relationships for star schema queries

Business Value:
- Analyze transaction patterns by account lifecycle stage
- Measure customer engagement over time
- Track new account activation and usage patterns
- Support regulatory reporting with historical context
*/

{{ config(
    materialized='incremental',
    unique_key='account_id_hashed || transaction_date',
    partition_by={'field': 'transaction_date', 'data_type': 'date'},   -- BigQuery optimization
    cluster_by=['account_id_hashed']                                   -- Optional, speeds up lookups
) }}

with daily_transactions as (
    select
        account_id_hashed,
        transaction_date,
        transaction_count
        
    from {{ ref('stg_account_transactions') }}
    {% if is_incremental() %}
      where transaction_date > (select max(transaction_date) from {{ this }})
    {% endif %}
),

-- Get account context at transaction date
account_context as (
    select
        t.account_id_hashed,
        t.transaction_date,
        t.transaction_count,
        
        -- Find account status at transaction date
        a.account_status as account_status_at_date,
        a.user_id_hashed,
        a.account_type,
        a.created_at,
        
        -- Calculate days since account creation
        date_diff(t.transaction_date, date(a.created_at), day) as days_since_account_created
        
    from daily_transactions t
    left join {{ ref('dim_accounts') }} a 
        on t.account_id_hashed = a.account_id_hashed
        and t.transaction_date >= date(a.effective_from)
        and (a.effective_to is null or t.transaction_date < date(a.effective_to))
)

select 
    -- Generate fact key
    {{ dbt_utils.generate_surrogate_key(['account_id_hashed', 'transaction_date']) }} as activity_key,
    
    -- Dimensions
    account_id_hashed,
    user_id_hashed,
    account_type,
    transaction_date,
    
    -- Account context
    account_status_at_date,
    created_at as account_created_at,
    days_since_account_created,
    
    -- Metrics
    transaction_count as daily_transaction_count,
    
    -- Flags for easy filtering
    case when account_status_at_date = 'ACTIVE' then true else false end as is_account_active,
    
    -- Audit
    current_timestamp as _loaded_at
    
from account_context
