-- Description: Ensures account status changes follow valid business rules:
-- - First status must be ACTIVE (from CREATED event)
-- - CLOSED can only follow ACTIVE
-- - ACTIVE can follow CLOSED (via REOPENED event)
-- Critical because invalid status transitions indicate data corruption or missing events.

with account_transitions as (
    select 
        account_id_hashed,
        account_status as current_status,
        lag(account_status) over (
            partition by account_id_hashed 
            order by effective_from
        ) as previous_status,
        row_number() over (
            partition by account_id_hashed 
            order by effective_from
        ) as status_sequence
    from {{ ref('dim_accounts') }}
),

invalid_transitions as (
    select 
        account_id_hashed,
        current_status,
        previous_status,
        status_sequence
    from account_transitions
    where 
        -- First status must be ACTIVE
        (status_sequence = 1 and current_status != 'ACTIVE')
        or
        -- Invalid status transitions
        (previous_status = 'CLOSED' and current_status = 'CLOSED')
        or 
        (previous_status = 'ACTIVE' and current_status not in ('ACTIVE', 'CLOSED'))
        or
        (previous_status is not null and previous_status not in ('ACTIVE', 'CLOSED'))
)

select * from invalid_transitions