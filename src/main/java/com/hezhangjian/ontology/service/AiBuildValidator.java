package com.hezhangjian.ontology.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.hezhangjian.ontology.model.AiBuildSource;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

@Component
public class AiBuildValidator {
    private final ObjectMapper json;

    public AiBuildValidator(ObjectMapper json) {
        this.json = json;
    }

    public ObjectNode model(JsonNode input, List<AiBuildSource> sources) {
        ObjectNode result = object(input);
        Set<String> objects = ids(array(result, "objects", 30));
        if (objects.isEmpty()) throw invalid("模型至少需要一个对象类型");
        Set<String> accepted = new HashSet<>();
        for (JsonNode node : result.path("objects")) {
            named(node);
            JsonNode properties = array((ObjectNode) node, "properties", 30);
            ids(properties);
            int primary = 0;
            for (JsonNode property : properties) {
                named(property);
                if (!Set.of("STRING", "INTEGER", "LONG", "DECIMAL", "BOOLEAN", "DATE", "DATETIME", "JSON")
                        .contains(property.path("type").asText())) throw invalid("属性类型无效");
                if (property.path("primaryKey").asBoolean()) {
                    primary++;
                    if (!Set.of("STRING", "INTEGER", "LONG").contains(property.path("type").asText())) {
                        throw invalid("主键需要字符串或整数类型");
                    }
                    ((ObjectNode) property).put("required", true);
                }
            }
            if (primary != 1) throw invalid("每个对象类型必须有且只有一个主键");
            evidence((ObjectNode) node, sources);
            if (accepted(node)) accepted.add(node.path("id").asText());
        }
        ids(array(result, "relations", 60));
        for (JsonNode node : result.path("relations")) {
            named(node);
            if (!objects.contains(node.path("source").asText()) || !objects.contains(node.path("target").asText())) {
                throw invalid("关系引用了不存在的对象类型");
            }
            evidence((ObjectNode) node, sources);
            if (!accepted.contains(node.path("source").asText()) || !accepted.contains(node.path("target").asText())) {
                ((ObjectNode) node).put("accepted", false);
            }
        }
        ids(array(result, "rules", 30));
        for (JsonNode node : result.path("rules")) {
            named(node);
            text(node, "when", 2000);
            text(node, "then", 2000);
            evidence((ObjectNode) node, sources);
        }
        for (JsonNode question : array(result, "questions", 20)) {
            if (!question.isTextual() || question.asText().isBlank() || question.asText().length() > 2000) {
                throw invalid("推理问题必须是非空文本且不超过 2,000 字符");
            }
        }
        return result;
    }

    public ObjectNode instances(JsonNode input, JsonNode model, List<AiBuildSource> sources) {
        ObjectNode result = object(input);
        Map<String, JsonNode> types = new HashMap<>();
        model.path("objects").forEach(node -> { if (accepted(node)) types.put(node.path("id").asText(), node); });
        Map<String, JsonNode> links = new HashMap<>();
        model.path("relations").forEach(node -> { if (accepted(node)) links.put(node.path("id").asText(), node); });
        Map<String, JsonNode> instances = new HashMap<>();
        Set<String> identities = new HashSet<>();
        ids(array(result, "objects", 100));
        for (JsonNode node : result.path("objects")) {
            named(node);
            JsonNode type = types.get(node.path("typeId").asText());
            if (type == null) throw invalid("实例引用了未采纳的对象类型");
            if (!node.path("values").isObject()) throw invalid("实例属性必须为 JSON 对象");
            Set<String> properties = new HashSet<>();
            for (JsonNode property : type.path("properties")) {
                String id = property.path("id").asText();
                properties.add(id);
                JsonNode value = node.path("values").get(id);
                if (value == null || value.isNull()) {
                    if (property.path("required").asBoolean()) throw invalid("实例缺少必填属性：" + id);
                    continue;
                }
                boolean valid = switch (property.path("type").asText()) {
                    case "BOOLEAN" -> value.isBoolean();
                    case "DECIMAL" -> value.isNumber();
                    case "INTEGER", "LONG" -> value.isIntegralNumber();
                    case "JSON" -> true;
                    default -> value.isTextual();
                };
                if (!valid) throw invalid("实例属性类型不匹配：" + id);
                if (property.path("primaryKey").asBoolean()
                        && !identities.add(node.path("typeId").asText() + ":" + value)) {
                    throw invalid("同一类型包含重复主键，请合并实例");
                }
            }
            node.path("values").fieldNames().forEachRemaining(key -> {
                if (!properties.contains(key)) throw invalid("实例包含未定义属性：" + key);
            });
            evidence((ObjectNode) node, sources);
            instances.put(node.path("id").asText(), node);
        }
        ids(array(result, "relations", 160));
        for (JsonNode node : result.path("relations")) {
            JsonNode link = links.get(node.path("typeId").asText());
            JsonNode source = instances.get(node.path("source").asText());
            JsonNode target = instances.get(node.path("target").asText());
            if (link == null || source == null || target == null
                    || !source.path("typeId").equals(link.path("source"))
                    || !target.path("typeId").equals(link.path("target"))) {
                throw invalid("关系实例的类型或端点不匹配");
            }
            evidence((ObjectNode) node, sources);
            if (!accepted(source) || !accepted(target)) ((ObjectNode) node).put("accepted", false);
        }
        return result;
    }

    public static boolean accepted(JsonNode node) {
        return node.path("accepted").asBoolean(true);
    }

    private void evidence(ObjectNode node, List<AiBuildSource> sources) {
        if (node.path("existing").asBoolean()) return;
        JsonNode evidence = node.path("evidence");
        String sourceId = evidence.path("sourceId").asText();
        String quote = evidence.path("quote").asText();
        boolean verified = !quote.isBlank() && sources.stream().anyMatch(source -> sourceId.equals(source.getId())
                && source.getText().replaceAll("\\s+", "").contains(quote.replaceAll("\\s+", "")));
        ObjectNode checked = evidence.isObject() ? (ObjectNode) evidence : json.createObjectNode();
        checked.put("verified", verified);
        node.set("evidence", checked);
        if (!verified) node.put("accepted", false);
        else if (!node.has("accepted")) node.put("accepted", true);
    }

    private ObjectNode object(JsonNode input) {
        if (input == null || !input.isObject()) throw invalid("模型必须为 JSON 对象");
        return ((ObjectNode) input).deepCopy();
    }

    private JsonNode array(ObjectNode node, String key, int maximum) {
        if (!node.has(key)) node.putArray(key);
        JsonNode values = node.get(key);
        if (!values.isArray() || values.size() > maximum) throw invalid(key + " 数量或格式无效");
        return values;
    }

    private Set<String> ids(JsonNode nodes) {
        Set<String> ids = new HashSet<>();
        for (JsonNode node : nodes) {
            String id = node.path("id").asText();
            if (!node.isObject() || !id.matches("[A-Za-z][A-Za-z0-9_]{0,31}") || !ids.add(id.toLowerCase(java.util.Locale.ROOT))) {
                throw invalid("标识必须唯一、以字母开头且不超过 32 字符");
            }
        }
        Set<String> exact = new HashSet<>();
        nodes.forEach(node -> exact.add(node.path("id").asText()));
        return exact;
    }

    private void named(JsonNode node) {
        text(node, "name", 240);
    }

    private void text(JsonNode node, String field, int maximum) {
        if (!node.path(field).isTextual() || node.path(field).asText().isBlank()
                || node.path(field).asText().length() > maximum) throw invalid(field + " 为空或过长");
    }

    private ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }
}
