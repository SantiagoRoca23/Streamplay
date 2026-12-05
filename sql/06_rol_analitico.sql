DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'streamplay_lectura') THEN
        CREATE ROLE streamplay_lectura NOLOGIN;
    END IF;
END;
$$;

GRANT USAGE ON SCHEMA semana1 TO streamplay_lectura;
GRANT SELECT ON semana1.consultas_curada TO streamplay_lectura;
