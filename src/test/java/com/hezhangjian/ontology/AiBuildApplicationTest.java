package com.hezhangjian.ontology;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.hezhangjian.ontology.client.AiBuildModelClient;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

@AutoConfigureMockMvc
@DirtiesContext
@SpringBootTest(properties = {"spring.config.import=", "spring.profiles.active=local",
        "spring.datasource.url=jdbc:h2:mem:ai_build_tests;MODE=PostgreSQL;DB_CLOSE_DELAY=-1;DATABASE_TO_LOWER=TRUE"})
class AiBuildApplicationTest {
    private static final String MODEL = """
            {"objects":[{"id":"Equipment","name":"设备","description":"物理设备",
              "properties":[{"id":"id","name":"编号","type":"STRING","required":true,"primaryKey":true}],
              "evidence":{"sourceId":"manual","quote":"设备 EQ001 属于 HX200 型号。"}}],
             "relations":[],"rules":[],"questions":["如何识别设备？"]}
            """;

    private static final String INSTANCES = """
            {"objects":[{"id":"eq1","name":"EQ001","typeId":"Equipment","values":{"id":"EQ001"},
              "evidence":{"sourceId":"manual","quote":"设备 EQ001 属于 HX200 型号。"}}],"relations":[]}
            """;

    @Autowired
    private MockMvc mvc;

    @Autowired
    private ObjectMapper json;

    @MockitoBean
    private AiBuildModelClient client;

    @Test
    void reviewExtractAndCompletePersistsDraftsWithEvidenceAndTenantIsolation() throws Exception {
        String base = ontology();
        when(client.model()).thenReturn("test-deepseek");
        when(client.generate(anyString(), anyString(), isNull())).thenReturn(json.readTree(MODEL), json.readTree(INSTANCES));
        JsonNode build = create(base, request()).andExpect(status().isCreated())
                .andExpect(header().string("Location", org.hamcrest.Matchers.startsWith(base + "/ai-builds/")))
                .andExpect(jsonPath("$.modelDraft.objects[0].evidence.verified").value(true))
                .andExpect(jsonPath("$.status").value("MODEL_REVIEW"))
                .andReturn().getResponse().getContentAsString().transform(this::read);
        String path = base + "/ai-builds/" + build.path("id").asText();
        mvc.perform(get(ontology() + "/ai-builds/" + build.path("id").asText())).andExpect(status().isNotFound());
        postJson(path + "/completion", "{\"revision\":1}").andExpect(status().isUnprocessableEntity());
        postJson(path + "/instance-extractions", "{\"revision\":1}")
                .andExpect(status().isOk()).andExpect(jsonPath("$.instances.objects[0].values.id").value("EQ001"))
                .andExpect(jsonPath("$.status").value("INSTANCE_REVIEW"));
        mvc.perform(patch(path).contentType(MediaType.APPLICATION_JSON)
                .content("{\"revision\":2,\"modelDraft\":" + MODEL + "}"))
                .andExpect(status().isUnprocessableEntity());
        postJson(path + "/completion", "{\"revision\":1}").andExpect(status().isConflict());
        postJson(path + "/completion", "{\"revision\":2}")
                .andExpect(status().isOk()).andExpect(jsonPath("$.status").value("COMPLETED"));
        postJson(path + "/completion", "{\"revision\":2}").andExpect(status().isOk());
        mvc.perform(get(base + "/object-types")).andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].id").value("Equipment"))
                .andExpect(jsonPath("$[0].lifecycle").value("DRAFT"))
                .andExpect(jsonPath("$[0].definition.aiBuildId").value(build.path("id").asText()))
                .andExpect(jsonPath("$[0].properties[0].primaryKey").value(true));
        mvc.perform(get(base + "/summary")).andExpect(status().isOk())
                .andExpect(jsonPath("$.resourceCounts.OBJECT_TYPE").value(1));
        mvc.perform(get(base + "/object-types/Equipment/backing")).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("DRAFT"))
                .andExpect(jsonPath("$.projectionStatus").value("NOT_DEPLOYED"));
        mvc.perform(get(path)).andExpect(status().isOk())
                .andExpect(jsonPath("$.instances.objects[0].evidence.verified").value(true));
        ObjectNode incremental = request();
        incremental.put("mode", "EXTEND").put("extractTypes", false);
        create(base, incremental).andExpect(status().isCreated())
                .andExpect(jsonPath("$.modelDraft.objects[0].existing").value(true));
    }

    @Test
    void forgedExistingFlagsCannotBypassEvidenceAndStaleEditsAreRejected() throws Exception {
        String base = ontology();
        ObjectNode output = (ObjectNode) json.readTree(MODEL);
        ObjectNode object = (ObjectNode) output.path("objects").get(0);
        object.put("existing", true);
        ((ObjectNode) object.path("evidence")).put("quote", "不存在的证据");
        when(client.generate(anyString(), anyString(), isNull())).thenReturn(output);
        JsonNode build = create(base, request()).andExpect(status().isCreated())
                .andExpect(jsonPath("$.modelDraft.objects[0].accepted").value(false))
                .andExpect(jsonPath("$.modelDraft.objects[0].evidence.verified").value(false))
                .andReturn().getResponse().getContentAsString().transform(this::read);
        String path = base + "/ai-builds/" + build.path("id").asText();
        postJson(path + "/instance-extractions", "{\"revision\":1}").andExpect(status().isUnprocessableEntity());
        mvc.perform(patch(path).contentType(MediaType.APPLICATION_JSON)
                .content("{\"revision\":1,\"modelDraft\":" + MODEL + "}"))
                .andExpect(status().isOk()).andExpect(jsonPath("$.revision").value(2));
        mvc.perform(patch(path).contentType(MediaType.APPLICATION_JSON)
                .content("{\"revision\":1,\"modelDraft\":" + MODEL + "}"))
                .andExpect(status().isConflict());
    }

    @Test
    void invalidOptionsAndUnknownReferenceNeverCreateBuilds() throws Exception {
        String base = ontology();
        ObjectNode input = request().put("extractTypes", false);
        create(base, input).andExpect(status().isUnprocessableEntity());
        input = request().put("mode", "EXTEND");
        create(base, input).andExpect(status().isUnprocessableEntity());
        ObjectNode model = (ObjectNode) json.readTree(MODEL);
        model.withArray("relations").addObject().put("id", "broken").put("name", "无效关系")
                .put("source", "Equipment").put("target", "Missing");
        when(client.generate(anyString(), anyString(), isNull())).thenReturn(model);
        create(base, request()).andExpect(status().isUnprocessableEntity());
        mvc.perform(get(base + "/ai-builds")).andExpect(status().isOk()).andExpect(jsonPath("$").isEmpty());
    }

    @Test
    void completionConflictRollsBackDraftsAndKeepsReviewRecoverable() throws Exception {
        String base = ontology();
        when(client.generate(anyString(), anyString(), isNull())).thenReturn(json.readTree(MODEL));
        String first = create(base, request().put("extractInstances", false)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString().transform(this::read).path("id").asText();
        String second = create(base, request().put("extractInstances", false)).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString().transform(this::read).path("id").asText();
        for (String id : new String[]{first, second}) postJson(base + "/ai-builds/" + id + "/instance-extractions", "{\"revision\":1}").andExpect(status().isOk());
        postJson(base + "/ai-builds/" + first + "/completion", "{\"revision\":2}").andExpect(status().isOk());
        postJson(base + "/ai-builds/" + second + "/completion", "{\"revision\":2}").andExpect(status().isConflict());
        mvc.perform(get(base + "/ai-builds/" + second)).andExpect(jsonPath("$.status").value("INSTANCE_REVIEW"));
        String response = mvc.perform(get(base + "/object-types")).andReturn().getResponse().getContentAsString();
        assertThat(read(response)).hasSize(1);
    }

    private String ontology() throws Exception {
        String name = "test" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        postJson("/api/v1/ontologies", "{\"id\":\"" + name + "\",\"name\":\"AI test\"}").andExpect(status().isCreated());
        return "/api/v1/ontologies/" + name;
    }

    private ObjectNode request() {
        ObjectNode value = json.createObjectNode().put("name", "设备本体").put("goal", "识别设备与故障规则")
                .put("mode", "NEW").put("extractTypes", true).put("extractInstances", true).put("chunkSize", 1600);
        value.putArray("sources").addObject().put("id", "manual").put("name", "维修手册")
                .put("text", "设备 EQ001 属于 HX200 型号。");
        return value;
    }

    private ResultActions create(String base, ObjectNode request) throws Exception {
        return postJson(base + "/ai-builds", request.toString());
    }

    private ResultActions postJson(String path, String body) throws Exception {
        return mvc.perform(post(path).contentType(MediaType.APPLICATION_JSON).content(body));
    }

    private JsonNode read(String value) {
        try { return json.readTree(value); } catch (Exception failure) { throw new IllegalStateException(failure); }
    }
}
