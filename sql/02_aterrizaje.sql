CREATE TEMP TABLE aterrizaje (
    clave text PRIMARY KEY CHECK (btrim(clave) <> ''),
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object')
) ON COMMIT DROP;
