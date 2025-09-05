# Monzo Data Warehouse (dbt Project)

A comprehensive analytics data warehouse for Monzo built with [dbt](https://www.getdbt.com/). This project implements a modern data architecture using dimensional modeling principles to create fact and dimension tables for account lifecycle, transactional activity, and user engagement analytics with robust data quality controls.

## Table of Contents

- [Architecture](#architecture)
- [Data Model](#data-model)
- [Project Structure](#project-structure)
- [Data Sources](#data-sources)
- [Testing Strategy](#testing-strategy)

## Architecture

The project follows a layered architecture pattern with clear separation of concerns, implementing dimensional modeling principles:

```
┌─────────────────────────────────────────────────────────────┐
│                        SOURCES                              │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────┐ │
│  │account_     │ │account_     │ │account_     │ │account_ │ │
│  │created      │ │closed       │ │reopened     │ │transact.│ │
│  └─────────────┘ └─────────────┘ └─────────────┘ └─────────┘ │
└─────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────┐
│                      STAGING LAYER                          │
│  ┌─────────────────────────────────────────────────────────┐ │
│  │        stg_account_created                              │ │
│  │        stg_account_closed                               │ │
│  │        stg_account_reopened                             │ │
│  │        stg_account_transactions                         │ │
│  └─────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────┐
│                   INTERMEDIATE LAYER                        │
│  ┌─────────────────────────────────────────────────────────┐ │
│  │            int_account_lifecycle                        │ │
│  │        (Unified event stream + SCD prep)               │ │
│  └─────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────┘
                                │
                                ▼
┌─────────────────────────────────────────────────────────────┐
│                      MARTS LAYER                            │
│  ┌─────────────┐ ┌─────────────┐ ┌─────────────┐ ┌─────────┐ │
│  │dim_accounts │ │fct_account_ │ │fct_user_    │ │fct_user_│ │
│  │(SCD Type 2) │ │daily_       │ │daily_       │ │activity_│ │
│  │             │ │activity     │ │activity     │ │metrics  │ │
│  └─────────────┘ └─────────────┘ └─────────────┘ └─────────┘ │
└─────────────────────────────────────────────────────────────┘
```

## Data Model

### Staging Layer
Cleans and standardizes raw source data with consistent naming conventions and data types.

| Model | Purpose | Key Features |
|-------|---------|--------------|
| `stg_account_created` | Account creation events | Standardized timestamps, data validation |
| `stg_account_closed` | Account closure events | Event timestamp normalization |
| `stg_account_reopened` | Account reopening events | Consistent event structure |
| `stg_account_transactions` | Daily transaction aggregates | Transaction count validation |

### Intermediate Layer
Unifies and prepares data for dimensional modeling.

| Model | Purpose | Key Features |
|-------|---------|--------------|
| `int_account_lifecycle` | Unified event stream | Event unification, attribute propagation, SCD preparation |

### Marts Layer
Business-ready dimensional models optimized for analytics using star schema design.

#### Dimensions

**`dim_accounts`** - Master account dimension with SCD Type 2
- **Grain**: One record per account per status change
- **Key Features**: 
  - Surrogate key (`account_key`) for fact table relationships
  - SCD Type 2 fields (`effective_from`, `effective_to`, `is_current`)
  - Account lifecycle metrics (reopen count, latest closure/reopening)
  - Complete audit trail

#### Facts

**`fct_account_daily_activity`** - Daily transaction activity with account context
- **Grain**: One record per account per day (where transactions occurred)
- **Key Features**:
  - Point-in-time account status lookup
  - Days since account creation
  - Business-friendly flags for filtering
  - Incremental processing with partitioning

**`fct_user_daily_activity`** - User-level daily activity metrics
- **Grain**: One record per user per day
- **Key Features**:
  - User-level transaction aggregation
  - Open account status tracking
  - 7-day rolling activity flags

**`fct_user_activity_metrics`** - Aggregated user engagement metrics
- **Grain**: One record per day
- **Key Features**:
  - 7-day active user rate calculation
  - User engagement trend analysis

## Project Structure

```
AE_THT_SS/
├── dbt_project.yml                    # dbt project configuration
├── README.md                          # This documentation
├── .gitignore                         # Git ignore patterns
├── analyses/                          # dbt analysis scripts
├── macros/                            # Custom dbt macros
├── models/
│   ├── intermediate/                  # Intermediate models
│   │   ├── int_account_lifecycle.sql  # Unified event stream
│   │   └── intermediate.yml           # Model documentation
│   ├── marts/                         # Data marts (facts & dimensions)
│   │   ├── dim_accounts.sql           # SCD Type 2 account dimension
│   │   ├── fct_account_daily_activity.sql
│   │   ├── fct_user_daily_activity.sql
│   │   ├── fct_user_activity_metrics.sql
│   │   └── marts.yml                  # Marts documentation
│   └── staging/                       # Staging models
│       └── monzo_datawarehouse/
│           ├── monzo_dw.yml           # Source definitions
│           ├── staging.yml            # Staging model docs
│           ├── stg_account_created.sql
│           ├── stg_account_closed.sql
│           ├── stg_account_reopened.sql
│           └── stg_account_transactions.sql
├── seeds/                             # Seed data files
├── snapshots/                         # dbt snapshots
└── tests/                             # Custom data tests
    ├── assert_all_accounts_have_creation_record.sql
    ├── assert_no_overlapping_scd_periods.sql
    ├── assert_referential_integrity_with_sources.sql
    ├── assert_single_current_record_per_account.sql
    └── assert_valid_account_status_transitions.sql
```

## Data Sources

The project sources data from the following BigQuery tables in the `analytics-take-home-test` dataset:

### Source Tables

| Table | Description | Freshness | Key Columns |
|-------|-------------|-----------|-------------|
| `account_created` | Account creation events | 12h warning, 24h error | `account_id_hashed`, `user_id_hashed`, `account_type`, `created_ts` |
| `account_closed` | Account closure events | 12h warning, 24h error | `account_id_hashed`, `closed_ts` |
| `account_reopened` | Account reopening events | 12h warning, 24h error | `account_id_hashed`, `reopened_ts` |
| `account_transactions` | Daily transaction counts | 12h warning, 24h error | `account_id_hashed`, `date`, `transactions_num` |

### Source Configuration
- **Dataset**: `analytics-take-home-test`
- **Freshness Checks**: Configured with 12-hour warning and 24-hour error thresholds
- **Data Tests**: Column-level tests for not null, unique, and range validations

## Testing Strategy

The project implements a comprehensive data quality framework with multiple testing layers:

### 1. Source-Level Tests
- **Freshness Checks**: Monitor data recency with configurable thresholds
- **Column Tests**: Not null, unique, and range validations on source columns

### 2. Model-Level Tests
- **Column Tests**: Data type and constraint validations
- **Uniqueness Tests**: Surrogate key uniqueness validation
- **Referential Integrity**: Foreign key relationship validation

### 3. Custom Business Logic Tests

| Test | Purpose | Business Rule |
|------|---------|---------------|
| `assert_all_accounts_have_creation_record` | Every account must have a creation event | Data completeness |
| `assert_no_overlapping_scd_periods` | SCD Type 2 periods cannot overlap | Data integrity |
| `assert_referential_integrity_with_sources` | All accounts exist in source and dimension | Data lineage |
| `assert_single_current_record_per_account` | Only one current record per account | SCD Type 2 correctness |
| `assert_valid_account_status_transitions` | Valid account status change sequences | Business logic |

### 4. Data Quality Monitoring
- **Automated Testing**: All tests run on every dbt build
- **Test Documentation**: Each test includes business context and failure impact
- **Data Lineage**: Complete traceability from source to mart


