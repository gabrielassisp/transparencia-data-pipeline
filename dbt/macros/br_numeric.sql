{#- Converte valores da API ("1.234.567,89" ou 1234567.89) em NUMERIC. -#}
{% macro br_numeric(expr) -%}
    case
        when regexp_contains({{ expr }}, r',') then
            safe_cast(replace(replace({{ expr }}, '.', ''), ',', '.') as numeric)
        else safe_cast({{ expr }} as numeric)
    end
{%- endmacro %}
