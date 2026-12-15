-- SCD tipo 2 dos órgãos: quando o nome ou o órgão superior de um órgão muda
-- (reestruturação de ministérios, por exemplo), o snapshot fecha a linha antiga
-- (dbt_valid_to) e abre uma nova. Assim cada despesa fica ligada à versão do
-- órgão que valia no ano em que ocorreu.
{% snapshot snap_orgaos %}
{{ config(
    target_schema='transparencia_snapshots',
    unique_key='cod_orgao',
    strategy='check',
    check_cols=['nome_orgao', 'cod_orgao_superior', 'nome_orgao_superior']
) }}
-- Uma linha por órgão: a versão do ano mais recente carregado.
select cod_orgao, nome_orgao, cod_orgao_superior, nome_orgao_superior
from {{ ref('stg_despesas_por_orgao') }}
where cod_orgao is not null
qualify row_number() over (partition by cod_orgao order by ano desc, carregado_em desc) = 1
{% endsnapshot %}
