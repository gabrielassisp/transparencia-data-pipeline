-- Despesa anual por órgão. Os nomes dos campos seguem o Swagger do endpoint
-- /despesas/por-orgao e devem ser conferidos com a primeira carga real.
with origem as (
    select payload, _carregado_em, _ano
    from {{ source('bronze', 'despesas_por_orgao') }}
)
select
    safe_cast(coalesce(json_value(payload, '$.ano'), _ano) as int64)      as ano,
    json_value(payload, '$.codigoOrgao')                                  as cod_orgao,
    json_value(payload, '$.orgao')                                        as nome_orgao,
    json_value(payload, '$.codigoOrgaoSuperior')                          as cod_orgao_superior,
    json_value(payload, '$.orgaoSuperior')                                as nome_orgao_superior,
    {{ br_numeric("json_value(payload, '$.empenhado')") }}                as valor_empenhado,
    {{ br_numeric("json_value(payload, '$.liquidado')") }}                as valor_liquidado,
    {{ br_numeric("json_value(payload, '$.pago')") }}                     as valor_pago,
    timestamp(_carregado_em)                                              as carregado_em
from origem
