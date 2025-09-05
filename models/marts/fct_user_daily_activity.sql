/*
Purpose:
This model calculates user-level daily and 7-day rolling activity metrics.

Business Rules:
1. A user is considered active only if:
   * They have at least one transaction on the day, AND
   * They have at least one open account on the same day.
2. Transactions made after all accounts are closed are excluded.
3. Users with only closed accounts (never had an open account) are excluded.

Outputs:
* total_transactions      → Sum of all transactions across accounts for a user/day
* has_open_account        → Whether the user had at least one open account that day
* is_user_active_today    → Daily activity flag (transaction + open account)
* is_user_active_7d       → Rolling 7-day activity flag
*/


{{ config(
    materialized='table',
    partition_by={
        'field': 'transaction_date',
        'data_type': 'date',
        'granularity': 'month'
    }
) }}

-- Start from account-level daily activity
with account_daily as (
    select 
        account_id_hashed,
        user_id_hashed,
        transaction_date,
        transaction_count,
        account_status_at_date
    from {{ ref('fct_account_daily_activity') }}
),

-- Collapse to user-level daily activity
user_daily as (
    select
        user_id_hashed,
        transaction_date,
        
        -- Total transactions across all accounts
        sum(transaction_count) as total_transactions,
        
        -- User has at least one open account on this day
        case when max(case when account_status_at_date = 'ACTIVE' then 1 else 0 end) = 1 
             then 1 else 0 end as has_open_account,

        -- Active if at least one transaction AND at least one open account
        case 
            when sum(transaction_count) > 0 
             and max(case when account_status_at_date = 'ACTIVE' then 1 else 0 end) = 1
            then 1 else 0 
        end as is_user_active_today
    from account_daily
    group by user_id_hashed, transaction_date
),

-- Add 7-day rolling activity flag (only counts days where user had an open account)
rolling_activity as (
    select
        user_id_hashed,
        transaction_date,
        total_transactions,
        has_open_account,
        is_user_active_today,
        
        case when sum(is_user_active_today) over (
            partition by user_id_hashed
            order by transaction_date
            range between interval 6 day preceding and current row
        ) > 0 then 1 else 0 end as is_user_active_7d
    from user_daily
)

select *
from rolling_activity
