package com.hezhangjian.ontology.repo;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.sql.SQLException;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Repository;
import org.springframework.web.server.ResponseStatusException;

/** Persists reviewed additions as drafts without invoking deployment or projections. */
@Repository
public class AiBuildDraftWriter {
    private final SqlRepository jdbc;

    private final String jsonParameter;

    public AiBuildDraftWriter(SqlRepository jdbc, DataSource source) throws SQLException {
        this.jdbc = jdbc;
        try (var connection = source.getConnection()) {
            this.jsonParameter = "H2".equals(connection.getMetaData().getDatabaseProductName())
                    ? "? FORMAT JSON" : "CAST(? AS jsonb)";
        }
    }

    public void save(UUID ontologyId, String buildId, JsonNode model) {
        Map<String, UUID> objectIds = new HashMap<>();
        jdbc.query("SELECT api_name,id FROM control.ontology_resources WHERE ontology_id=? AND kind='OBJECT_TYPE'",
                (row, index) -> { objectIds.put(row.getString(1), row.getObject(2, UUID.class)); return true; }, ontologyId);
        for (JsonNode node : model.path("objects")) {
            if (!node.path("accepted").asBoolean(true) || node.path("existing").asBoolean()) continue;
            UUID id = UUID.randomUUID();
            UUID version = UUID.randomUUID();
            resource(ontologyId, buildId, "OBJECT_TYPE", id, version, node, null, null);
            objectIds.put(node.path("id").asText(), id);
            jdbc.update("INSERT INTO control.object_type_versions(version_id,resource_id,source_mode) VALUES (?,?,'ACTION')",
                    version, id);
            for (JsonNode property : node.path("properties")) {
                UUID propertyId = UUID.randomUUID();
                boolean primary = property.path("primaryKey").asBoolean();
                jdbc.update("INSERT INTO control.properties(id,object_type_id,api_name,physical_key) VALUES (?,?,?,?)",
                        propertyId, id, property.path("id").asText(), "p_" + token(propertyId));
                jdbc.update("""
                        INSERT INTO control.property_versions
                        (id,property_id,object_type_version_id,display_name,value_type,required,primary_key,title_property,action_writable)
                        VALUES (?,?,?,?,?,?,?,?,?)
                        """, UUID.randomUUID(), propertyId, version, property.path("name").asText(),
                        property.path("type").asText(), property.path("required").asBoolean(), primary, primary, !primary);
                if (primary) jdbc.update("UPDATE control.object_type_versions SET primary_property_id=?,title_property_id=? WHERE version_id=?",
                        propertyId, propertyId, version);
            }
        }
        for (JsonNode node : model.path("relations")) {
            if (!node.path("accepted").asBoolean(true) || node.path("existing").asBoolean()) continue;
            UUID left = objectIds.get(node.path("source").asText());
            UUID right = objectIds.get(node.path("target").asText());
            if (left == null || right == null) throw new ResponseStatusException(HttpStatus.CONFLICT, "关系端点已改变，请重新构建");
            UUID id = UUID.randomUUID();
            UUID version = UUID.randomUUID();
            resource(ontologyId, buildId, "LINK_TYPE", id, version, node, left, right);
            jdbc.update("""
                    INSERT INTO control.link_type_versions
                    (version_id,resource_id,left_object_type_id,right_object_type_id,cardinality,source_mode,left_display_name,right_display_name)
                    VALUES (?,?,?,?,'N:M','MANUAL',?,?)
                    """, version, id, left, right, node.path("name").asText(), node.path("name").asText());
        }
    }

    private void resource(UUID ontologyId, String buildId, String kind, UUID id, UUID version,
                          JsonNode node, UUID left, UUID right) {
        Integer count = jdbc.queryForObject("SELECT count(*) FROM control.ontology_resources WHERE ontology_id=? AND kind=? AND lower(api_name)=lower(?)",
                Integer.class, ontologyId, kind, node.path("id").asText());
        if (count != null && count > 0) throw new ResponseStatusException(HttpStatus.CONFLICT,
                "类型标识已存在：" + node.path("id").asText() + "。请使用增量构建或修改草稿标识");
        ObjectNode definition = node.deepCopy();
        definition.put("aiBuildId", buildId);
        definition.put("sourceMode", left == null ? "ACTION" : "MANUAL");
        if (left != null) {
            definition.put("leftObjectTypeId", left.toString());
            definition.put("rightObjectTypeId", right.toString());
            definition.put("cardinality", "N:M");
        }
        jdbc.update("""
                INSERT INTO control.ontology_resources
                (id,ontology_id,kind,api_name,display_name,description,physical_key,maturity)
                VALUES (?,?,?,?,?,?,?,'EXPERIMENTAL')
                """, id, ontologyId, kind, node.path("id").asText(), node.path("name").asText(),
                node.path("description").asText(""), (left == null ? "ot_" : "lt_") + token(id));
        jdbc.update("""
                INSERT INTO control.ontology_resource_versions
                (id,resource_id,version,lifecycle,display_name,description,maturity,definition,fingerprint)
                VALUES (?,?,1,'DRAFT',?,?,'EXPERIMENTAL',%s,?)
                """.formatted(jsonParameter), version, id, node.path("name").asText(),
                node.path("description").asText(""), definition.toString(), token(UUID.randomUUID()));
    }

    private String token(UUID id) {
        return id.toString().replace("-", "");
    }
}
