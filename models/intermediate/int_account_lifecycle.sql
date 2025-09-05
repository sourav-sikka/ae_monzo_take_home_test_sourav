/*
Purpose: Creates a unified event stream combining account creation, closure, and reopening events.
This intermediate model serves as the foundation for building the SCD Type 2 dimension.

Business Logic:
- Account creation establishes initial ACTIVE state
- Account closure transitions to CLOSED state  
- Account reopening transitions back to ACTIVE state
- Account attributes (user_id, account_type) are propagated from creation event to all subsequent events
*/

{{ config(
    materialized='incremental',
    unique_key='account_id_hashed || event_timestamp || event_type'
) }}

with account_events as (

    -- Account creation events
    select
        account_id_hashed,
        created_timestamp as event_timestamp,
        'CREATED' as event_type,
        user_id_hashed,
        account_type,
        cast(null as timestamp) as closed_timestamp,
        cast(null as timestamp) as reopened_timestamp
    from {{ ref('stg_account_created') }}
    {% if is_incremental() %}
      where created_timestamp > (
        select max(event_timestamp) 
        from {{ this }} 
        where event_type = 'CREATED'
      )
    {% endif %}

    union all

    -- Account closure events  
    select
        account_id_hashed,
        closed_timestamp as event_timestamp,
        'CLOSED' as event_type,
        null as user_id_hashed,
        null as account_type,
        closed_timestamp,
        cast(null as timestamp) as reopened_timestamp
    from {{ ref('stg_account_closed') }}
    {% if is_incremental() %}
      where closed_timestamp > (
        select max(event_timestamp) 
        from {{ this }} 
        where event_type = 'CLOSED'
      )
    {% endif %}

    union all

    -- Account reopening events
    select
        account_id_hashed,
        reopened_timestamp as event_timestamp,
        'REOPENED' as event_type,
        null as user_id_hashed,
        null as account_type,
        cast(null as timestamp) as closed_timestamp,
        reopened_timestamp
    from {{ ref('stg_account_reopened') }}
    {% if is_incremental() %}
      where reopened_timestamp > (
        select max(event_timestamp) 
        from {{ this }} 
        where event_type = 'REOPENED'
      )
    {% endif %}
),

-- Fill in account attributes for all events
events_with_attributes as (
    select
        e.*,
        first_value(e.user_id_hashed ignore nulls) over (
            partition by e.account_id_hashed 
            order by e.event_timestamp 
            rows unbounded preceding
        ) as account_user_id_hashed,
        first_value(e.account_type ignore nulls) over (
            partition by e.account_id_hashed 
            order by e.event_timestamp 
            rows unbounded preceding
        ) as account_account_type
    from account_events e
)

select * from events_with_attributes
