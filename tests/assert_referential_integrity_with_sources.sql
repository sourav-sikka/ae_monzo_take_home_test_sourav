-- Description: Ensures all accounts in dim_accounts exist in source tables
-- and vice versa, detecting orphaned or missing records.
-- Critical for maintaining data lineage and completeness.

with source_accounts as (
    select distinct account_id_hashed
    from {{ ref('int_account_lifecycle') }}
),

dim_accounts as (
    select distinct account_id_hashed  
    from {{ ref('dim_accounts') }}
),

integrity_issues as (
    select 
        coalesce(s.account_id_hashed, d.account_id_hashed) as account_id_hashed,
        case 
            when s.account_id_hashed is null then 'MISSING_FROM_SOURCE'
            when d.account_id_hashed is null then 'MISSING_FROM_DIM'
            else 'OK'
        end as issue_type
    from source_accounts s
    full outer join dim_accounts d on s.account_id_hashed = d.account_id_hashed
    where s.account_id_hashed is null or d.account_id_hashed is null
)

select * from integrity_issues