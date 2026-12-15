-- Fato anual de despesas por órgão, ligada à versão do órgão vigente no fim do ano.
-- Anos anteriores ao primeiro snapshot usam a primeira versão conhecida.
{{ config(cluster_by=['cod_orgao']) }}
with despesas as (
    select * from {{ ref('stg_despesas_por_orgao') }}
),
orgaos as (
    select *, row_number() over (partition by cod_orgao order by valido_de) = 1 as primeira_versao
    from {{ ref('dim_orgao') }}
)
select
    o.sk_orgao,
    d.cod_orgao,
    d.ano,
    d.valor_empenhado,
    d.valor_liquidado,
    d.valor_pago,
    safe_divide(d.valor_pago, d.valor_empenhado) as taxa_execucao
from despesas d
left join orgaos o
    on o.cod_orgao = d.cod_orgao
   and (
        timestamp(date(d.ano, 12, 31)) >= o.valido_de and timestamp(date(d.ano, 12, 31)) < coalesce(o.valido_ate, timestamp('9999-12-31'))
        or (o.primeira_versao and timestamp(date(d.ano, 12, 31)) < o.valido_de)
   )
