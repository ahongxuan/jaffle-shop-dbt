# Jaffle Shop: Analytics Engineering with dbt

A practice project that transforms customer, order, and payment data into reusable analytics models using **SQL, dbt, Jinja, and YAML**.

I built this project to practice how a data team organizes transformation logic, checks data quality, and turns raw warehouse tables into datasets that answer business questions.

**Project at a glance:** 3 source tables · 3 staging models · 2 mart models · data tests · source freshness checks

## What this project does

The project combines Jaffle Shop customer and order data with Stripe payment data already loaded into a warehouse. Its outputs support questions such as:

- When did each customer place their first and most recent orders?
- How many orders has each customer placed?
- What payment amount is associated with an order or customer?

This implements the transformation step of an ELT workflow. Extracting data from applications and loading the raw tables happen upstream. The Stripe models read warehouse tables rather than calling the Stripe API. See [dbt's explanation of models and warehouse transformations](https://docs.getdbt.com/docs/build/models).

## How the data moves

```mermaid
flowchart LR
    C["jaffle_shop.customers"] --> SC["stg_jaffle_shop__customers"]
    O["jaffle_shop.orders"] --> SO["stg_jaffle_shop__orders"]
    P["stripe.payment"] --> SP["stg_stripe__payments"]
    SO --> F["fct_orders"]
    SP --> F
    SC --> D["dim_customers"]
    SO --> D
    F --> D
```

All three sources are configured in the `jaffle_raw` database. The names shown before the staging models are their source schemas and tables.

### Staging: standardize source data

Staging models provide consistent names and simple transformations close to each source. They are configured as **views** in [dbt_project.yml](dbt_project.yml).

| Model | Expected grain | Main transformation |
| --- | --- | --- |
| [stg_jaffle_shop__customers](models/staging/jaffle_shop/stg_jaffle_shop__customers.sql) | One row per customer | Rename `id` to `customer_id`; retain customer names. |
| [stg_jaffle_shop__orders](models/staging/jaffle_shop/stg_jaffle_shop__orders.sql) | One row per order | Rename identifiers; retain order date and status. |
| [stg_stripe__payments](models/staging/stripe/stg_stripe__payments.sql) | One row per payment | Standardize identifiers and payment method; convert cents to dollars. |

### Marts: organize data around business questions

Mart models combine staging data into outputs for analysis. They are configured as **tables**.

| Model | Purpose | Main output |
| --- | --- | --- |
| [fct_orders](models/marts/finance/fct_orders.sql) | Combine orders with their payments | `order_id`, `customer_id`, and aggregated `amount` |
| [dim_customers](models/marts/dim_customers.sql) | Summarize each customer's order history and payment amount | Customer names, first/latest order dates, order count, and `lifetime_value` |

`fct_orders` is intended to have one row per order; an unpaid-order edge case remains, described under [Current limitations and next steps](#current-limitations-and-next-steps). The `lifetime_value` field currently sums recorded payment amounts and is not a predictive customer lifetime value model.

## What I learned

### 1. Separate source cleanup from business logic

I practiced keeping renaming and unit conversion in staging, then placing joins and aggregations in marts. This makes each model easier to understand and gives downstream analysis a shared starting point.

### 2. Use dependencies to organize SQL execution

I used `source()` to reference raw data and `ref()` to connect models. For example:

```sql
-- Read an upstream source table
from {{ source('stripe', 'payment') }}

-- Reuse a model within the project
from {{ ref('stg_stripe__payments') }}
```

These references describe the dependency graph. dbt can build models in dependency order and show how upstream changes affect downstream outputs, reducing the need to maintain a manual script sequence.

### 3. Treat data assumptions as tests

I practiced expressing expectations in YAML: identifiers should be unique and present, categories should match known values, and order customers should exist in the customer model. This turns assumptions into repeatable checks rather than relying only on manual inspection.

### 4. Distinguish valid data from fresh data

A dataset can satisfy its column checks while still being out of date. I configured freshness thresholds for orders and payments to practice checking whether upstream loads are recent enough for reporting.

### 5. Build business metrics from joins and aggregations

I used common table expressions, left joins, `sum`, `count`, `min`, `max`, and `coalesce` to summarize customer activity. This also highlights why the grain of each model matters: joins and grouping choices determine whether orders are preserved and amounts are counted correctly.

### 6. Choose how models are stored

I configured staging as views and marts as tables. Views keep staging lightweight, while tables store the results of the mart transformations for subsequent queries. The right choice depends on data size, refresh needs, query patterns, and warehouse cost; this project does not include performance benchmarks.

## Why this approach is useful for data projects

Operational data is usually spread across several tables with different names, structures, and meanings. A transformation project creates a common analytical layer that multiple reports can reuse.

| Common data-project need | How this project addresses it |
| --- | --- |
| Consistent business logic | Customer summaries and payment aggregations live in shared models. |
| Traceable outputs | `source()` and `ref()` connect each mart to its upstream data. |
| Repeatable validation | Data tests check defined assumptions whenever they are run. |
| Easier maintenance | Small models separate source-specific changes from business transformations. |
| Reviewable changes | SQL and YAML can be versioned and reviewed through Git. |

These practices are useful for analytics engineering, warehouse transformation, and preparing datasets for business intelligence. A complete pipeline also needs ingestion, scheduling, access controls, and operational monitoring beyond the models in this repository.

## Data quality and freshness

The tests are defined alongside the staging models in [_stg_jaffle_shop.yml](models/staging/jaffle_shop/_stg_jaffle_shop.yml) and [_stg_stripe.yml](models/staging/stripe/_stg_stripe.yml).

| Check | Current coverage |
| --- | --- |
| `unique` and `not_null` | Staging customer, order, and payment identifiers |
| `accepted_values` | Order status and payment method |
| `relationships` | Non-null order `customer_id` values must exist in staged customers |
| `not_null` and `dbt_utils.expression_is_true` | Payment amounts must be present and nonnegative |

These are data assertions, not database constraints. Passing them establishes the configured expectations, not that every business rule is correct. See [dbt data tests](https://docs.getdbt.com/docs/build/data-tests).

Freshness settings are defined in the two source YAML files:

| Source | Load timestamp | Warn after | Error after |
| --- | --- | --- | --- |
| [jaffle_shop.orders](models/staging/jaffle_shop/_src_jaffle_shop.yml) | `_etl_loaded_at` | 12 hours | 1 day |
| [stripe.payment](models/staging/stripe/_src_stripe.yml) | `_batched_at` | 12 hours | 24 hours |

Customers currently have no freshness check. Freshness is checked when the corresponding command runs; these settings do not schedule monitoring. See [dbt freshness configuration](https://docs.getdbt.com/reference/resource-configs/freshness).

## Project structure

```text
.
├── dbt_project.yml            # Profile selection, model paths, materializations
├── packages.yml               # Direct package dependencies
├── package-lock.yml           # Resolved package versions
├── models/
│   ├── staging/
│   │   ├── jaffle_shop/        # Customer/order sources, models, and tests
│   │   └── stripe/             # Payment source, model, and tests
│   └── marts/
│       ├── dim_customers.sql
│       └── finance/
│           └── fct_orders.sql
├── analyses/
├── macros/
├── seeds/
├── snapshots/
└── tests/
```

The last five directories currently contain placeholders. The implemented data tests live in YAML under `models/`; the repository does not include seed data, custom macros, or snapshot models.

## Running the project

### 1. Prepare dbt and the source data

For a local dbt Core workflow, install a compatible dbt release and the adapter for your warehouse. The nested test `arguments:` syntax requires **dbt Core 1.10.5 or later**; see the [data test property reference](https://docs.getdbt.com/reference/resource-properties/data-tests). Runtime and adapter versions are not pinned in this repository.

You need a warehouse connection with permission to read the source tables and create models in a target schema. Load or provision these tables before running the project:

| Source table | Columns used by this project |
| --- | --- |
| `jaffle_raw.jaffle_shop.customers` | `id`, `first_name`, `last_name` |
| `jaffle_raw.jaffle_shop.orders` | `id`, `user_id`, `order_date`, `status`, `_etl_loaded_at` |
| `jaffle_raw.stripe.payment` | `id`, `orderid`, `paymentmethod`, `status`, `amount`, `created`, `_batched_at` |

The database/schema names can be adapted in the source YAML files to match your environment.

### 2. Clone and check the project configuration

```bash
git clone https://github.com/ahongxuan/jaffle-shop-dbt.git
cd jaffle-shop-dbt
```

The current project name is `dbt-jaffle-shop`. Before running locally, change both `name` and the matching key under `models` in `dbt_project.yml` to `dbt_jaffle_shop`, preserving the other settings:

```yaml
name: 'dbt_jaffle_shop'

models:
  dbt_jaffle_shop:
    staging:
      +materialized: view
    marts:
      +materialized: table
```

dbt requires project names to use letters, digits, and underscores, and not begin with a digit. See [dbt project naming rules](https://docs.getdbt.com/reference/project-configs/name).

### 3. Configure the warehouse connection

The project selects `profile: 'default'`. For local execution, create a profile named `default` in an external `profiles.yml`, commonly at `~/.dbt/profiles.yml`, using the configuration for your adapter. Set its target database/schema and authentication credentials. See [dbt profiles](https://docs.getdbt.com/docs/local/profiles.yml).

For dbt Cloud/platform, configure the warehouse connection and development or deployment credentials in the platform. The repository does not specify a warehouse provider or include credentials.

Keep passwords, tokens, and private keys outside version control. dbt supports secret environment variables in profile configuration; see [secret environment variables](https://docs.getdbt.com/reference/dbt-jinja-functions/env_var#secrets). Add any local credential files to your Git exclusions before creating them inside the repository.

### 4. Install dependencies, validate, and build

```bash
dbt deps
dbt debug
dbt source freshness
dbt build
```

- `dbt deps` installs package dependencies. The project declares `dbt-labs/codegen` at `0.14.1`; the lockfile also records `dbt_utils` at `1.4.1`, supplied through codegen's dependencies and used by the amount test.
- `dbt debug` checks the connection and configuration.
- `dbt source freshness` checks the configured source timestamps. On dbt v2, `dbt freshness` is the recommended command; the source-only command remains supported.
- `dbt build` builds selected resources and runs their tests in dependency order. See the [build command documentation](https://docs.getdbt.com/reference/commands/build).

To inspect models and lineage locally, generate and serve the documentation:

```bash
dbt docs generate
dbt docs serve
```

These commands require a configured environment. The repository does not contain warehouse execution results or a validated runtime/adapter compatibility matrix.

## Current limitations and next steps

- **Preserve the order grain.** `fct_orders` currently selects `p.order_id` from the payment side of a left join. Orders with no matching payment receive a null ID; several unpaid orders for one customer can be grouped together. Selecting the order-side identifier and adding mart key tests would address this edge case.
- **Define payment eligibility.** Payment amounts are currently summed without filtering payment status or modeling refund treatment. Clarify these rules before interpreting `amount` or `lifetime_value` as recognized revenue.
- **Expand test coverage.** Add mart uniqueness/non-null checks, payment-to-order relationships, and tests for customers without orders, orders without payments, and multiple payments per order.
- **Improve reproducibility and operations.** Pin a supported runtime and adapter, declare directly used packages explicitly, add model/column descriptions, and automate builds and freshness checks in CI or scheduled jobs.

## References

- [dbt models and ELT](https://docs.getdbt.com/docs/build/models)
- [dbt data tests](https://docs.getdbt.com/docs/build/data-tests)
- [Source freshness configuration](https://docs.getdbt.com/reference/resource-configs/freshness)
- [Local connection profiles](https://docs.getdbt.com/docs/local/profiles.yml)
- [dbt documentation commands](https://docs.getdbt.com/reference/commands/cmd-docs)

