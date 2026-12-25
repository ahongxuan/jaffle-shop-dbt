{{ config(
    materialized = 'view'
)}}

with customers as (

    select * from {{ ref('stg_jaffle_shop__customers') }}
),

orders as (

    select * from {{ ref('stg_jaffle_shop__orders') }}

),

employees as(
    select * from {{ ref('employees')}}
),

customer_lifetime_value as(
    select customer_id,
           coalesce(sum(amount),0) as lifetime_amount
    from {{ ref('fct_orders') }}
    group by 1

),


customer_orders as (

    select
        customer_id,

        min(order_date) as first_order_date,
        max(order_date) as most_recent_order_date,
        count(order_id) as number_of_orders

    from orders

    group by 1

),


final as (

    select
        customers.customer_id,
        customers.first_name,
        customers.last_name,
        customer_orders.first_order_date,
        customer_orders.most_recent_order_date,
        coalesce(customer_orders.number_of_orders, 0) as number_of_orders,
        coalesce(customer_lifetime_value.lifetime_amount, 0) as lifetime_value,
        e.employee_id

        

    from customers

    left join customer_orders using (customer_id)

    left join customer_lifetime_value using (customer_id)

    left join employees e on e.customer_id = customers.customer_id

)

select * from final