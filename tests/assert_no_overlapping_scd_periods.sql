-- Description: Validates that SCD Type 2 implementation is correct by ensuring
-- no two records for the same account have overlapping effective periods.
-- Critical because overlapping periods would break dimensional modeling principles.

with overlapping_periods as (
    select 
        account_id_hashed,
        count(*) as overlapping_count
    from (
        select 
            a1.account_id_hashed,
            a1.effective_from as period1_start,
            coalesce(a1.effective_to, cast('9999-12-31' as timestamp)) as period1_end,
            a2.effective_from as period2_start,
            coalesce(a2.effective_to, cast('9999-12-31' as timestamp)) as period2_end
        from {{ ref('dim_accounts_scd2') }} a1
        join {{ ref('dim_accounts_scd2') }} a2 
            on a1.account_id_hashed = a2.account_id_hashed 
            and a1.account_key != a2.account_key
        where a1.effective_from < coalesce(a2.effective_to, cast('9999-12-31' as timestamp))
          and coalesce(a1.effective_to, cast('9999-12-31' as timestamp)) > a2.effective_from
    ) overlaps
    group by account_id_hashed
    having count(*) > 0
)

select * from overlapping_periods
