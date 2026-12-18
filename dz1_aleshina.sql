--задача 1
set search_path to dz1;

with monthly_purchases as (
    select distinct
        customer_id,
        date_trunc('month', created_at)::date as purchase_month
    from orders
    where status != 'cancelled'
),
cohort_activity as (
    select
        customer_id,
        purchase_month,
        min(purchase_month) over (
            partition by customer_id
        ) as cohort_month
    from monthly_purchases
),

cohort_counts as (
    select
        cohort_month,
        count(*) filter (where purchase_month = cohort_month) as cohort_size,
        count(*) filter (where purchase_month = cohort_month + interval '1 month') as m1,
        count(*) filter (where purchase_month = cohort_month + interval '2 months') as m2,
        count(*) filter (where purchase_month = cohort_month + interval '3 months') as m3,
        count(*) filter (where purchase_month = cohort_month + interval '4 months') as m4,
        count(*) filter (where purchase_month = cohort_month + interval '5 months') as m5,
        count(*) filter (where purchase_month = cohort_month + interval '6 months') as m6
    from cohort_activity
    group by cohort_month
)

select
    cohort_month,
    cohort_size,
    100.0 as month_0,

    case when cohort_month + interval '1 month' < date '2025-01-01'
        then round(100.0 * m1 / cohort_size, 1)
    end as month_1,

    case when cohort_month + interval '2 months' < date '2025-01-01'
        then round(100.0 * m2 / cohort_size, 1)
    end as month_2,

    case when cohort_month + interval '3 months' < date '2025-01-01'
        then round(100.0 * m3 / cohort_size, 1)
    end as month_3,

    case when cohort_month + interval '4 months' < date '2025-01-01'
        then round(100.0 * m4 / cohort_size, 1)
    end as month_4,

    case when cohort_month + interval '5 months' < date '2025-01-01'
        then round(100.0 * m5 / cohort_size, 1)
    end as month_5,

    case when cohort_month + interval '6 months' < date '2025-01-01'
        then round(100.0 * m6 / cohort_size, 1)
    end as month_6

from cohort_counts
order by cohort_month;

-- задача 2а
with funnel as (
    select
        case event_type
            when 'view' then 1
            when 'cart' then 2
            when 'order' then 3
        end as step,
        event_type,
        count(distinct customer_id) as clients
    from events
    group by event_type
)

select
    step,
    event_type,
    clients,
    round(
        100.0 * clients /
        nullif(lag(clients) over (order by step), 0), 2
    ) as conversion_previous,
    round(
        100.0 * clients /
        nullif(first_value(clients) over (order by step), 0), 2
    ) as conversion_first
from funnel
order by step;

--задача 2б
with weekly_funnel as (
    select
        date_trunc('week', created_at)::date as week_start,
        count(distinct created_at::date) as days_with_events,

        count(distinct customer_id)
            filter (where event_type = 'view') as views,

        count(distinct customer_id)
            filter (where event_type = 'cart') as carts,

        count(distinct customer_id)
            filter (where event_type = 'order') as orders

    from events
    group by week_start
)

select
    week_start,
    days_with_events,
    views,
    carts,
    orders,
    round(100.0 * carts / nullif(views, 0), 2) as view_to_cart,
    round(100.0 * orders / nullif(carts, 0), 2) as cart_to_order,
    round(100.0 * orders / nullif(views, 0), 2) as view_to_order
from weekly_funnel
order by week_start;

-- задача 3а
with calendar as (
    select generate_series(
        date '2024-01-01',
        date '2024-12-31',
        interval '1 day'
    )::date as day
),

daily_revenue as (
    select
        o.created_at::date as day,
        sum(oi.quantity * oi.unit_price) as revenue
    from orders o
    join order_items oi on o.order_id = oi.order_id
    where o.status != 'cancelled'
        and o.created_at >= '2024-01-01'
        and o.created_at < '2025-01-01'
    group by o.created_at::date
),

all_days as (
    select
        c.day,
        coalesce(d.revenue, 0) as revenue
    from calendar c
    left join daily_revenue d on c.day = d.day
),

daily_stats as (
    select
        day,
        revenue,
        round(avg(revenue) over (
            order by day
            rows between 6 preceding and current row
        ), 2) as moving_avg_7,

        sum(revenue) over (
            partition by date_trunc('month', day)
            order by day
            rows between unbounded preceding and current row
        ) as monthly_cumulative_revenue
    from all_days
)

select *
from daily_stats
order by day;

-- задача 3б
with category_revenue as (
    select
        date_trunc('month', o.created_at)::date as month,
        p.category,
        sum(oi.quantity * oi.unit_price) as revenue
    from orders o
    join order_items oi on o.order_id = oi.order_id
    join products p on oi.product_id = p.product_id
    where o.status != 'cancelled'
    group by month, p.category
),

category_stats as (
    select
        month,
        category,
        revenue,

        sum(revenue) over (
            partition by month
        ) as total_revenue,

        lag(revenue) over (
            partition by category
            order by month
        ) as previous_revenue,

        row_number() over (
            partition by month
            order by revenue desc, category
        ) as place

    from category_revenue
)

select
    month,
    place,
    category,
    revenue,

    round(
        100.0 * revenue / nullif(total_revenue, 0), 2
    ) as revenue_share,

    round(
        100.0 * (revenue - previous_revenue) /
        nullif(previous_revenue, 0), 2
    ) as revenue_change

from category_stats
where place <= 3
order by month, place;

-- задача 4.1. до оптимизации

explain (analyze, buffers)
select event_type, count(*)
from events
where created_at::date = '2024-12-10'
group by event_type;

-- задача 4.2. до оптимизации

explain (analyze, buffers)
select event_id, event_type, product_id, created_at
from events
where customer_id = 777
order by created_at desc
limit 20;


-- задача 4.3. до оптимизации

explain (analyze, buffers)
select *
from customers
where lower(email) = 'user4242@example.com';

-- создание индексов

create index idx_events_created_at
on events (created_at);

create index idx_events_customer_created
on events (customer_id, created_at desc);

create index idx_customers_lower_email
on customers (lower(email));

-- задача 4.1. после оптимизации

explain (analyze, buffers)
select event_type, count(*)
from events
where created_at >= timestamp '2024-12-10'
    and created_at < timestamp '2024-12-11'
group by event_type;

-- задача 4.2 после оптимизации

explain (analyze, buffers)
select event_id, event_type, product_id, created_at
from events
where customer_id = 777
order by created_at desc
limit 20;

-- задача 4.3 после оптимизации

explain (analyze, buffers)
select *
from customers
where lower(email) = 'user4242@example.com';

-- задача 5г создание партиций

create table events_part (
    event_id bigint not null,
    customer_id int not null references customers(customer_id),
    event_type text not null
        check (event_type in ('view', 'cart', 'order')),
    product_id int references products(product_id),
    created_at timestamp not null,
    primary key (event_id, created_at)
) partition by range (created_at);

create table events_part_oct
partition of events_part
for values from ('2024-10-01') to ('2024-11-01');

create table events_part_nov
partition of events_part
for values from ('2024-11-01') to ('2024-12-01');

create table events_part_dec
partition of events_part
for values from ('2024-12-01') to ('2025-01-01');

insert into events_part
select * from events;

create index idx_events_part_customer_created
on events_part (customer_id, created_at desc);

analyze events_part;

-- задача 5г план воронки

explain (analyze, buffers)
with daily_funnel as (
    select
        created_at::date as day,
        count(distinct customer_id)
            filter (where event_type = 'view') as views,
        count(distinct customer_id)
            filter (where event_type = 'cart') as carts,
        count(distinct customer_id)
            filter (where event_type = 'order') as orders
    from events_part
    where created_at >= '2024-12-25'
        and created_at < '2025-01-01'
    group by created_at::date
)

select
    day,
    views,
    carts,
    orders,
    round(100.0 * carts / nullif(views, 0), 2) as view_to_cart,
    round(100.0 * orders / nullif(carts, 0), 2) as cart_to_order,
    round(100.0 * orders / nullif(views, 0), 2) as view_to_order
from daily_funnel
order by day;

-- задача 5г история клиента

explain (analyze, buffers)
select event_id, event_type, product_id, created_at
from events_part
where customer_id = 777
    and created_at >= '2024-11-15'
    and created_at < '2024-12-15'
order by created_at desc;

-- задача 5г удаление через delete

begin;

do $$
declare
    started_at timestamptz := clock_timestamp();
begin
    delete from events_part
    where created_at >= '2024-10-01'
        and created_at < '2024-11-01';

    raise notice 'delete: % ms',
        round(extract(epoch from
            (clock_timestamp() - started_at)) * 1000, 2);
end;
$$;

rollback;

-- задача 5г удаление партиции

begin;

do $$
declare
    started_at timestamptz := clock_timestamp();
begin
    alter table events_part
    detach partition events_part_oct;

    drop table events_part_oct;

    raise notice 'detach + drop: % ms',
        round(extract(epoch from
            (clock_timestamp() - started_at)) * 1000, 2);
end;
$$;

rollback;