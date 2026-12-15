-- Dimensão de órgãos com histórico (SCD tipo 2), a partir do snapshot.
select
    {{ dbt_utils.generate_surrogate_key(['cod_orgao', 'dbt_valid_from']) }} as sk_orgao,
    cod_orgao,
    nome_orgao,
    cod_orgao_superior,
    nome_orgao_superior,
    dbt_valid_from                                   as valido_de,
    dbt_valid_to                                     as valido_ate,
    dbt_valid_to is null                             as versao_atual
from {{ ref('snap_orgaos') }}
