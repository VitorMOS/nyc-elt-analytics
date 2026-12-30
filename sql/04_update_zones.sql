-- Garante que ambas as dimensões possuam a coluna borough
ALTER TABLE dim_pickup_zone ADD COLUMN IF NOT EXISTS borough TEXT;
ALTER TABLE dim_dropoff_zone ADD COLUMN IF NOT EXISTS borough TEXT;

-- Atualiza nomes e distritos (borough) na dimensão de embarque
UPDATE dim_pickup_zone d
SET zone_label = t.zone,
    borough    = t.borough
FROM tmp_zones t
WHERE d.zone_key = t.location_id;

-- Atualiza nomes e distritos (borough) na dimensão de desembarque
UPDATE dim_dropoff_zone d
SET zone_label = t.zone,
    borough    = t.borough
FROM tmp_zones t
WHERE d.zone_key = t.location_id;

-- Limpa a tabela temporária da sessão
DROP TABLE IF EXISTS tmp_zones;