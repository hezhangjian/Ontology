package com.hezhangjian.ontology;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.hezhangjian.ontology.service.ModelingInstanceStatistics;
import java.util.List;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.core.env.Environment;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;

@AutoConfigureMockMvc
@DirtiesContext
@SpringBootTest(properties = {"spring.config.import=", "spring.profiles.active="})
class LocalApplicationTest {
    @Autowired
    private DataSource dataSource;

    @Autowired
    private Environment environment;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ModelingInstanceStatistics instanceStatistics;

    @Autowired
    private MockMvc mvc;

    @Test
    void apiAndManagementEndpointsUseApiPrefix() throws Exception {
        mvc.perform(get("/api/actuator/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
        mvc.perform(get("/api/actuator/info"))
                .andExpect(status().isOk());
        for (String path : List.of("/actuator/health", "/actuator/info", "/v1/ontologies")) {
            mvc.perform(get(path)).andExpect(status().isNotFound());
        }
    }

    @Test
    @Transactional
    void portalPagesReadEmptyLocalState() throws Exception {
        mvc.perform(post("/api/v1/ontologies")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"id":"portal-test","name":"Portal test"}
                                """))
                .andExpect(status().isCreated());

        String base = "/api/v1/ontologies/portal-test";
        for (String path : List.of(
                "/action-types", "/agents/00000000-0000-0000-0000-00000000b001/conversations",
                "/connections?size=20", "/credentials?usable=true", "/dashboards", "/datasets",
                "/explorer/home", "/functions", "/health", "/interfaces", "/link-types",
                "/object-types", "/pipelines?size=20", "/properties", "/summary")) {
            mvc.perform(get(base + path)).andExpect(status().isOk());
        }
        mvc.perform(post(base + "/search/objects")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"query":"","mode":"ALL","tab":"ALL","size":50}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.objects").isEmpty());

        String conversations = base + "/agents/00000000-0000-0000-0000-00000000b001/conversations";
        var created = mvc.perform(post(conversations)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"title":"Local conversation"}
                                """))
                .andExpect(status().isCreated())
                .andReturn();
        mvc.perform(get(created.getResponse().getHeader("Location")))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Local conversation"));
        mvc.perform(get(conversations))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].title").value("Local conversation"));
    }

    @Test
    @Transactional
    void dashboardSummaryCountsStoredPagesAndWidgets() throws Exception {
        mvc.perform(post("/api/v1/ontologies")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"id":"dashboard-test","name":"Dashboard test"}
                                """))
                .andExpect(status().isCreated());
        UUID ontologyId = jdbc.queryForObject(
                "SELECT id FROM control.ontologies WHERE api_name='dashboard-test'", UUID.class);
        UUID dashboardId = UUID.randomUUID();
        UUID draftId = UUID.randomUUID();
        jdbc.update("""
                INSERT INTO control.dashboards
                  (id,ontology_id,name,owner_id,owner_name,visibility,lifecycle,refresh_policy)
                VALUES (?,?,'Local dashboard','local','Local','PRIVATE','DRAFT','MANUAL')
                """, dashboardId, ontologyId);
        jdbc.update("""
                INSERT INTO control.dashboard_drafts
                  (id,dashboard_id,definition,schema_version,status,updated_by)
                VALUES (?,?,? FORMAT JSON,1,'DRAFT','local')
                """, draftId, dashboardId,
                "{\"schemaVersion\":1,\"pages\":[{},{}],\"widgets\":[{}]}");
        jdbc.update("UPDATE control.dashboards SET active_draft_id=? WHERE id=?", draftId, dashboardId);

        mvc.perform(get("/api/v1/ontologies/dashboard-test/dashboards"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$[0].pageCount").value(2))
                .andExpect(jsonPath("$[0].widgetCount").value(1));
    }

    @Test
    @Transactional
    void relationCountsUseLatestSuccessfulEventAndRetainEmptyTypes() throws Exception {
        mvc.perform(post("/api/v1/ontologies")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"id":"relations-test","name":"Relations test"}
                                """))
                .andExpect(status().isCreated());
        UUID ontologyId = jdbc.queryForObject(
                "SELECT id FROM control.ontologies WHERE api_name='relations-test'", UUID.class);
        UUID populatedType = UUID.randomUUID();
        UUID emptyType = UUID.randomUUID();
        for (UUID typeId : List.of(populatedType, emptyType)) {
            jdbc.update("""
                    INSERT INTO control.ontology_resources
                      (id,ontology_id,kind,api_name,display_name,physical_key,maturity)
                    VALUES (?,?,'LINK_TYPE',?,'Test relation',?,'EXPERIMENTAL')
                    """, typeId, ontologyId, typeId.toString(), typeId.toString());
        }
        String prefix = ontologyId + ":relation:" + populatedType + ":";
        insertRelationEvent(ontologyId, prefix + "retained", 1, "relation.upsert", "PROJECTED");
        insertRelationEvent(ontologyId, prefix + "retained", 2, "relation.upsert", "STALE");
        insertRelationEvent(ontologyId, prefix + "retained", 3, "relation.delete", "DLQ");
        insertRelationEvent(ontologyId, prefix + "deleted", 1, "relation.upsert", "PROJECTED");
        insertRelationEvent(ontologyId, prefix + "deleted", 2, "relation.delete", "PROJECTED");

        assertThat(instanceStatistics.relationCounts(ontologyId))
                .containsEntry(populatedType.toString(), 1L)
                .containsEntry(emptyType.toString(), 0L)
                .hasSize(2);
    }

    private void insertRelationEvent(
            UUID ontologyId, String entityKey, long sequence, String eventType, String status) {
        jdbc.update("""
                INSERT INTO control.projection_ledger
                  (event_id,ontology_id,event_type,topic,message_id,entity_key,
                   projection_sequence,correlation_id,status)
                VALUES (?,?,?,'local','local',?,?,'local',?)
                """, UUID.randomUUID(), ontologyId, eventType, entityKey, sequence, status);
    }

    @Test
    void defaultProfileSupportsOntologyCrudInMemory() throws Exception {
        assertThat(environment.getDefaultProfiles()).containsExactly("local");
        try (var connection = dataSource.getConnection()) {
            assertThat(connection.getMetaData().getURL()).startsWith("jdbc:h2:mem:");
        }

        mvc.perform(get("/api/v1/ontologies"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$").isEmpty());

        var created = mvc.perform(post("/api/v1/ontologies")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"id":"local-test","name":"Local test"}
                                """))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").value("local-test"))
                .andReturn();

        mvc.perform(get("/api/v1/ontologies/local-test"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Local test"));

        mvc.perform(patch("/api/v1/ontologies/local-test")
                        .header("If-Match", created.getResponse().getHeader("ETag"))
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("""
                                {"name":"Updated local test"}
                                """))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.name").value("Updated local test"));

        mvc.perform(delete("/api/v1/ontologies/local-test"))
                .andExpect(status().isNoContent());
        mvc.perform(get("/api/v1/ontologies"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$").isEmpty());
    }
}
