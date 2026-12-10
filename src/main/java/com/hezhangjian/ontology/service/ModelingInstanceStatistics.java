package com.hezhangjian.ontology.service;

import com.hezhangjian.ontology.instance.ObjectInstanceAuthorityReader;
import com.hezhangjian.ontology.repo.SqlClientRepository;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

@Component
public class ModelingInstanceStatistics {
    private final ObjectInstanceAuthorityReader objects;

    private final SqlClientRepository jdbc;

    public ModelingInstanceStatistics(
            ObjectInstanceAuthorityReader objects, SqlClientRepository jdbc) {
        this.objects = objects;
        this.jdbc = jdbc;
    }

    public Map<String, Long> objectCounts(UUID ontologyId) {
        Map<String, Long> result = new LinkedHashMap<>();
        jdbc.sql("""
                SELECT id,physical_key,active_version
                FROM control.ontology_resources
                WHERE ontology_id=:ontology AND kind='OBJECT_TYPE'
                ORDER BY physical_key
                """).param("ontology", ontologyId)
                .query((row, number) -> new TypeBinding(
                        row.getObject("id", UUID.class),
                        row.getString("physical_key"),
                        row.getObject("active_version") != null))
                .list()
                .forEach(type -> result.put(
                        type.id().toString(),
                        type.published() ? objects.count(ontologyId, type.physicalKey()) : 0L));
        return Map.copyOf(result);
    }

    public Map<String, Long> relationCounts(UUID ontologyId) {
        Map<String, Long> result = new LinkedHashMap<>();
        jdbc.sql("""
                SELECT r.id,count(latest.entity_key) instance_count
                FROM control.ontology_resources r
                LEFT JOIN (
                  SELECT ledger.entity_key,ledger.event_type,
                         row_number() OVER (
                           PARTITION BY ledger.entity_key
                           ORDER BY ledger.projection_sequence DESC
                         ) AS position
                  FROM control.projection_ledger ledger
                  WHERE ledger.ontology_id=:ontology
                    AND ledger.status IN ('PROJECTED','STALE')
                ) latest ON latest.entity_key LIKE
                      (CAST(r.ontology_id AS text) || ':relation:' || r.physical_key || ':%')
                    AND latest.position=1
                    AND latest.event_type<>'relation.delete'
                WHERE r.ontology_id=:ontology AND r.kind='LINK_TYPE'
                GROUP BY r.id,r.physical_key
                ORDER BY r.physical_key
                """).param("ontology", ontologyId)
                .query((row, number) -> Map.entry(
                        row.getObject("id", UUID.class).toString(),
                        row.getLong("instance_count")))
                .list()
                .forEach(entry -> result.put(entry.getKey(), entry.getValue()));
        return Map.copyOf(result);
    }

    private record TypeBinding(UUID id, String physicalKey, boolean published) {}
}
