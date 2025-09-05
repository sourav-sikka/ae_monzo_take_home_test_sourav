/*
Purpose: Master dimension table for all Monzo accounts implementing SCD Type 2 methodology.
Tracks complete account lifecycle with historical state preservation.

SCD Type 2 Implementation:
- Each account status change creates a new record
- effective_from/effective_to define validity periods  
- is_current flag identifies latest record for each account
- account_key serves as surrogate key for fact table relationships

Business Rules:
- CREATED event establishes ACTIVE status
- CLOSED event establishes CLOSED status
- REOPENED event re-establishes ACTIVE status
- Account can transition: ACTIVE -> CLOSED -> ACTIVE (via reopening)

Data Quality Assumptions:
- Every account must have a CREATED event before other events
- Event timestamps accurately reflect actual occurrence time
- Account reopening can only occur after closure
*/

--#TODO: Make this model incremental after initial full refresh

{{ config(
    materialized='table',
    unique_key=['account_id_hashed', 'effective_from']
) }}

with account_state_changes as (
    select
        account_id_hashed,
        account_user_id_hashed as user_id_hashed,
        account_account_type as account_type,
        event_timestamp,
        event_type,
        -- Determine account status after each event
        case 
            when event_type = 'CREATED' then 'ACTIVE'
            when event_type = 'CLOSED' then 'CLOSED' 
            when event_type = 'REOPENED' then 'ACTIVE'
        end as account_status,
        -- Get next event timestamp for effective_to
        lead(event_timestamp) over (
            partition by account_id_hashed 
            order by event_timestamp
        ) as next_event_timestamp
    from {{ ref('int_account_lifecycle') }}
),

-- Get account creation details
account_creation as (
    select
        account_id_hashed,
        min(case when event_type = 'CREATED' then event_timestamp end) as created_at,
        min(case when event_type = 'CREATED' then cast(event_timestamp as date) end) as created_date
    from {{ ref('int_account_lifecycle') }}
    group by account_id_hashed
),

-- Calculate reopen counts and latest closure
account_metrics as (
    select
        account_id_hashed,
        sum(case when event_type = 'REOPENED' then 1 else 0 end) as total_reopen_count,
        max(case when event_type = 'CLOSED' then event_timestamp end) as latest_closed_at,
        max(case when event_type = 'REOPENED' then event_timestamp end) as latest_reopened_at
    from {{ ref('int_account_lifecycle') }}
    group by account_id_hashed
),

final as (
    select
        -- Surrogate key
        {{ dbt_utils.generate_surrogate_key(['s.account_id_hashed', 's.event_timestamp']) }} as account_key,
        
        -- Natural key
        s.account_id_hashed,
        
        -- Account attributes
        s.user_id_hashed,
        s.account_type,
        s.account_status,
        
        -- Timestamps
        c.created_at,
        c.created_date,
        m.latest_closed_at,
        m.latest_reopened_at,
        
        -- Metrics
        coalesce(m.total_reopen_count, 0) as reopen_count,
        
        -- SCD Type 2 fields
        s.event_timestamp as effective_from,
        s.next_event_timestamp as effective_to,
        case when s.next_event_timestamp is null then true else false end as is_current,
        
        -- Audit fields
        current_timestamp as _loaded_at
        
    from account_state_changes s
    left join account_creation c on s.account_id_hashed = c.account_id_hashed
    left join account_metrics m on s.account_id_hashed = m.account_id_hashed
)

select * from final