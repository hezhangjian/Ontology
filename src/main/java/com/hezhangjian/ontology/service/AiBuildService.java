package com.hezhangjian.ontology.service;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.hezhangjian.ontology.client.AiBuildModelClient;
import com.hezhangjian.ontology.model.AiBuild;
import com.hezhangjian.ontology.model.AiBuildConfig;
import com.hezhangjian.ontology.model.CreateAiBuildReq;
import com.hezhangjian.ontology.model.RefineAiBuildReq;
import com.hezhangjian.ontology.model.UpdateAiBuildReq;
import com.hezhangjian.ontology.repo.AiBuildDraftWriter;
import com.hezhangjian.ontology.repo.AiBuildStore;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.core.env.Environment;
import org.springframework.core.env.Profiles;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

@Service
@RequiredArgsConstructor
public class AiBuildService {
    private final AiBuildModelClient client;

    private final AiBuildDraftWriter drafts;

    private final AiBuildStore store;

    private final AiBuildValidator validator;

    private final Environment environment;

    private final ModelingService modeling;

    private final ObjectMapper json;

    private final OntologyLookupService ontologies;

    public AiBuildConfig config(String ontologyId) {
        ontologies.resolve(ontologyId);
        return new AiBuildConfig().configured(client.configured()).model(client.model()).provider("DeepSeek")
                .storage(environment.acceptsProfiles(Profiles.of("local")) ? "MEMORY" : "DATABASE");
    }

    public List<AiBuild> list(String ontologyId) {
        return store.list(ontologies.resolve(ontologyId));
    }

    public AiBuild get(String ontologyId, String id) {
        return store.get(ontologies.resolve(ontologyId), id);
    }

    public AiBuild create(String ontologyId, CreateAiBuildReq request, String key) {
        UUID internal = ontologies.resolve(ontologyId);
        validateRequest(request);
        AiBuild build = new AiBuild().id(UUID.randomUUID().toString().replace("-", ""))
                .name(request.getName().trim()).ontologyId(ontologyId).goal(request.getGoal().trim())
                .mode(request.getMode().getValue()).extractTypes(request.getExtractTypes())
                .extractInstances(request.getExtractInstances()).chunkSize(request.getChunkSize())
                .sources(request.getSources()).status("MODEL_REVIEW").revision(1).provider("DeepSeek").model(client.model())
                .createdAt(Instant.now().toString()).updatedAt(Instant.now().toString())
                .messages(new ArrayList<>()).instances(Map.of("objects", List.of(), "relations", List.of()));
        ObjectNode existing = "EXTEND".equals(build.getMode()) ? existingModel(internal) : emptyModel();
        if ("EXTEND".equals(build.getMode()) && existing.path("objects").isEmpty()) {
            throw bad("当前本体没有可复用的模型，请选择从零构建");
        }
        build.setModelDraft(map(existing));
        JsonNode result = Boolean.TRUE.equals(build.getExtractTypes())
                ? client.generate(AiBuildPrompts.MODEL, context(build, "根据业务目标和资料生成模型草稿"), key) : existing;
        build.setModelDraft(map(validator.model(mergeExisting(result, existing), build.getSources())));
        message(build, "assistant", "已完成资料分析，生成可审核的模型草稿。请核对概念、关系、规则和原文依据，确认模型后再抽取实例。");
        store.create(internal, build);
        return build;
    }

    public AiBuild update(String ontologyId, String id, UpdateAiBuildReq request) {
        AiBuild build = editable(ontologyId, id, request.getRevision());
        if (request.getModelDraft() != null) {
            requireStatus(build, "MODEL_REVIEW");
            JsonNode previous = json.valueToTree(build.getModelDraft());
            if (!Boolean.TRUE.equals(build.getExtractTypes()) && !previous.equals(json.valueToTree(request.getModelDraft()))) {
                throw bad("仅补充实例时不能修改模型");
            }
            build.setModelDraft(map(validator.model(mergeExisting(json.valueToTree(request.getModelDraft()), previous), build.getSources())));
        }
        if (request.getInstances() != null) {
            requireStatus(build, "INSTANCE_REVIEW");
            build.setInstances(map(validator.instances(withoutExisting(json.valueToTree(request.getInstances())),
                    json.valueToTree(build.getModelDraft()), build.getSources())));
        }
        return save(build);
    }

    public AiBuild refine(String ontologyId, String id, RefineAiBuildReq request, String key) {
        AiBuild build = editable(ontologyId, id, request.getRevision());
        requireStatus(build, "MODEL_REVIEW");
        if (!Boolean.TRUE.equals(build.getExtractTypes())) throw bad("本次只补充实例，不能修改模型");
        JsonNode result = client.generate(AiBuildPrompts.MODEL, context(build, request.getInstruction()), key);
        build.setModelDraft(map(validator.model(mergeExisting(result, json.valueToTree(build.getModelDraft())), build.getSources())));
        message(build, "user", request.getInstruction());
        message(build, "assistant", "已按要求重新生成草稿。请核对本次调整及其原文依据；已有类型保持不变。");
        return save(build);
    }

    public AiBuild extract(String ontologyId, String id, int revision, String key) {
        AiBuild build = editable(ontologyId, id, revision);
        requireStatus(build, "MODEL_REVIEW");
        ensureAccepted(build);
        if (Boolean.TRUE.equals(build.getExtractInstances())) {
            JsonNode result = client.generate(AiBuildPrompts.INSTANCES, context(build, "按照已确认且采纳的模型抽取实例"), key);
            build.setInstances(map(validator.instances(withoutExisting(result), json.valueToTree(build.getModelDraft()), build.getSources())));
        }
        build.setStatus("INSTANCE_REVIEW");
        message(build, "assistant", Boolean.TRUE.equals(build.getExtractInstances())
                ? "模型已确认，实例抽取完成。请核对属性值、关系端点与来源，再保存审核结果。" : "模型已确认，本次不抽取实例，可以保存审核结果。");
        return save(build);
    }

    @Transactional
    public AiBuild complete(String ontologyId, String id, int revision) {
        AiBuild build = get(ontologyId, id);
        if ("COMPLETED".equals(build.getStatus())) return build;
        checkRevision(build, revision);
        requireStatus(build, "INSTANCE_REVIEW");
        ensureAccepted(build);
        UUID internal = ontologies.resolve(ontologyId);
        drafts.save(internal, build.getId(), json.valueToTree(build.getModelDraft()));
        build.setStatus("COMPLETED");
        message(build, "assistant", "审核结果已保存。新增类型已进入本体管理的草稿；规则、实例与来源保存在本次构建记录中，可导出 JSON。尚未部署规则或发布实例到在线图谱。");
        return save(build);
    }

    private AiBuild editable(String ontologyId, String id, int revision) {
        AiBuild build = get(ontologyId, id);
        checkRevision(build, revision);
        if ("COMPLETED".equals(build.getStatus())) throw bad("已完成的构建不可修改，请新建增量构建");
        return build;
    }

    private void checkRevision(AiBuild build, int revision) {
        if (build.getRevision() != revision) throw new ResponseStatusException(HttpStatus.CONFLICT, "构建已更新，请重新打开记录");
    }

    private AiBuild save(AiBuild build) {
        int previous = build.getRevision();
        build.setRevision(previous + 1);
        build.setUpdatedAt(Instant.now().toString());
        store.update(ontologies.resolve(build.getOntologyId()), build, previous);
        return build;
    }

    private void requireStatus(AiBuild build, String expected) {
        if (!expected.equals(build.getStatus())) throw bad("当前阶段不支持此操作，请重新打开构建记录");
    }

    private void ensureAccepted(AiBuild build) {
        JsonNode model = json.valueToTree(build.getModelDraft());
        for (JsonNode node : model.path("objects")) if (AiBuildValidator.accepted(node)) return;
        throw bad("请至少采纳一个有原文依据的对象类型");
    }

    private void validateRequest(CreateAiBuildReq request) {
        if (!Boolean.TRUE.equals(request.getExtractTypes()) && !Boolean.TRUE.equals(request.getExtractInstances())) throw bad("请选择抽取内容");
        if (request.getMode() == CreateAiBuildReq.ModeEnum.NEW && !Boolean.TRUE.equals(request.getExtractTypes())) throw bad("从零构建必须生成模型");
        if (request.getSources() == null || request.getSources().isEmpty() || request.getSources().size() > 8) throw bad("请选择 1 至 8 份资料");
        Set<String> ids = new HashSet<>();
        int total = 0;
        for (var source : request.getSources()) {
            if (source.getId() == null || !source.getId().matches("[A-Za-z][A-Za-z0-9_]{0,31}") || !ids.add(source.getId())) throw bad("资料标识无效或重复");
            if (source.getName() == null || source.getName().isBlank() || source.getName().length() > 240
                    || source.getText() == null || source.getText().isBlank()) throw bad("资料名称或内容为空");
            total += source.getText().length();
        }
        if (total > 60000) throw bad("本次资料总长度不能超过 60,000 字符，请缩小范围");
    }

    private String context(AiBuild build, String instruction) {
        ObjectNode context = json.createObjectNode();
        context.put("goal", build.getGoal());
        context.put("instruction", instruction);
        context.put("mode", build.getMode());
        context.set("model", json.valueToTree(build.getModelDraft()));
        ArrayNode chunks = context.putArray("sourceChunks");
        for (var source : build.getSources()) {
            int offset = 0;
            int number = 1;
            while (offset < source.getText().length()) {
                int end = Math.min(offset + build.getChunkSize(), source.getText().length());
                chunks.addObject().put("sourceId", source.getId()).put("sourceName", source.getName())
                        .put("chunk", number++).put("text", source.getText().substring(offset, end));
                offset = end;
            }
        }
        return context.toString();
    }

    private ObjectNode existingModel(UUID ontologyId) {
        ObjectNode result = emptyModel();
        Map<String, String> ids = new java.util.HashMap<>();
        for (var resource : modeling.list(ontologyId, ModelingModels.ResourceKind.OBJECT_TYPE, null)) {
            ids.put(resource.id().toString(), resource.apiName());
            ObjectNode object = ((ArrayNode) result.get("objects")).addObject();
            object.put("id", resource.apiName()).put("name", resource.displayName()).put("description", resource.description())
                    .put("existing", true).put("accepted", true);
            ArrayNode properties = object.putArray("properties");
            for (var property : resource.properties()) properties.addObject().put("id", property.apiName())
                    .put("name", property.displayName()).put("type", property.valueType())
                    .put("required", property.required()).put("primaryKey", property.primaryKey());
        }
        for (var resource : modeling.list(ontologyId, ModelingModels.ResourceKind.LINK_TYPE, null)) {
            String source = ids.get(String.valueOf(resource.definition().get("leftObjectTypeId")));
            String target = ids.get(String.valueOf(resource.definition().get("rightObjectTypeId")));
            if (source != null && target != null) ((ArrayNode) result.get("relations")).addObject()
                    .put("id", resource.apiName()).put("name", resource.displayName()).put("description", resource.description())
                    .put("source", source).put("target", target).put("existing", true).put("accepted", true);
        }
        return result;
    }

    private ObjectNode emptyModel() {
        ObjectNode result = json.createObjectNode();
        for (String field : List.of("objects", "questions", "relations", "rules")) result.putArray(field);
        return result;
    }

    private JsonNode withoutExisting(JsonNode value) {
        JsonNode copy = value.deepCopy();
        for (String field : List.of("objects", "relations", "rules")) {
            for (JsonNode node : copy.path(field)) if (node.isObject()) ((ObjectNode) node).remove("existing");
        }
        return copy;
    }

    private JsonNode mergeExisting(JsonNode candidate, JsonNode previous) {
        JsonNode result = withoutExisting(candidate);
        for (String field : List.of("objects", "relations")) {
            if (!result.path(field).isArray()) ((ObjectNode) result).putArray(field);
            ArrayNode array = (ArrayNode) result.path(field);
            for (JsonNode existing : previous.path(field)) {
                if (!existing.path("existing").asBoolean()) continue;
                for (int index = array.size() - 1; index >= 0; index--) {
                    if (array.get(index).path("id").asText().equalsIgnoreCase(existing.path("id").asText())) array.remove(index);
                }
                array.add(existing.deepCopy());
            }
        }
        return result;
    }

    private Map<String, Object> map(JsonNode node) {
        return json.convertValue(node, new TypeReference<>() { });
    }

    private void message(AiBuild build, String role, String text) {
        build.getMessages().add(Map.of("role", role, "text", text));
    }

    private ResponseStatusException bad(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }
}
