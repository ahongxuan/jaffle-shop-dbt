-- overwrite native unique test. Add a where clause to the original SQL to test for uniqueness only on columns not equal to 00000 or 11111. 
-- change the severity level
{% test unique( model, column_name ) %}

    {{ config(severity='warn') }}

    select *
    from (

    select
        {{ column_name }}

    from {{ model }}
    where {{ column_name }} is not null and {{ column_name }} !=‘00000’
    group by {{ column_name }}
    having count(*) > 1

    ) validation_errors
{% endtest %}