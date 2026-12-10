CREATE TABLE control.ai_builds (
    id varchar(32) PRIMARY KEY,
    ontology_id uuid NOT NULL REFERENCES control.ontologies(id) ON DELETE CASCADE,
    revision integer NOT NULL,
    snapshot text NOT NULL,
    updated_at timestamp with time zone NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX ai_builds_ontology_updated ON control.ai_builds(ontology_id, updated_at DESC);
