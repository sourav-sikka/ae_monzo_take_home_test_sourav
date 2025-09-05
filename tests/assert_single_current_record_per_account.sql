-- Description: Ensures SCD Type 2 is properly maintained by validating that
-- exactly one record per account is marked as current (is_current = true).
-- Critical because multiple current records would break fact table joins.

-- tests/assert_single_current_record_per_account.sql
with current_record_counts as (
    select 
        account_id_hashed,
        sum(case when is_current then 1 else 0 end) as current_record_count,
        count(*) as total_records
    from {{ ref('dim_accounts') }}
    group by account_id_hashed
    having sum(case when is_current then 1 else 0 end) != 1
)

select * from current_record_counts
