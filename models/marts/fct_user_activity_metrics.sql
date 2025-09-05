/*
Purpose:
This model calculates the 7-day active user rate at a daily grain.

Business Definition:
7d_active_users represents the share of users who had at least one transaction 
in the past 7 days, divided by the total number of users who had at least one 
open account on that day.

Business Rules:
1. Numerator = Distinct users active at least once in the past 7 days (with an open account).
2. Denominator = Distinct users with at least one open account on that day.
3. Transactions made after account closure are excluded by upstream logic.

Outputs:
* transaction_date      → Date of metric calculation
* active_users_7d       → Number of distinct users active in the last 7 days
* total_open_users      → Number of distinct users with at least one open account
* active_user_rate_7d   → Share of open users who are active (numerator ÷ denominator)
*/


{{ config(
    materialized='table',
    partition_by={
        'field': 'transaction_date',
        'data_type': 'date',
        'granularity': 'month'
    }
) }}

with base as (
    select * from {{ ref('fct_user_daily_activity') }}
)

select
    transaction_date,
    count(distinct case when is_user_active_7d = 1 and has_open_account = 1 
                        then user_id_hashed end) as active_users_7d,
    count(distinct case when has_open_account = 1 then user_id_hashed end) as total_open_users,
    safe_divide(
        count(distinct case when is_user_active_7d = 1 and has_open_account = 1 
                            then user_id_hashed end),
        count(distinct case when has_open_account = 1 then user_id_hashed end)
    ) as active_user_rate_7d
from base
group by transaction_date
