package com.hezhangjian.ontology.client;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.hezhangjian.ontology.config.AgentProperties;
import java.net.URI;
import java.net.http.HttpClient;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.reactive.JdkClientHttpConnector;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.reactive.function.client.WebClientResponseException;
import org.springframework.web.server.ResponseStatusException;

@Component
public class AiBuildModelClient {
    private final AgentProperties properties;

    private final ObjectMapper json;

    private final WebClient web;

    public AiBuildModelClient(AgentProperties properties, ObjectMapper json, WebClient.Builder builder) {
        this.properties = properties;
        this.json = json;
        this.web = builder.clone().baseUrl(properties.deepseek().baseUrl().replaceAll("/+$", ""))
                .clientConnector(new JdkClientHttpConnector(HttpClient.newBuilder()
                        .connectTimeout(Duration.ofSeconds(15)).build()))
                .codecs(config -> config.defaultCodecs().maxInMemorySize(2 * 1024 * 1024)).build();
    }

    public boolean configured() {
        return properties.deepseek().apiKey() != null && !properties.deepseek().apiKey().isBlank();
    }

    public String model() {
        return properties.deepseek().model();
    }

    public JsonNode generate(String system, String input, String requestKey) {
        String key = requestKey == null || requestKey.isBlank() ? properties.deepseek().apiKey() : requestKey;
        if (key == null || key.isBlank()) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "请配置 DEEPSEEK_API_KEY 或输入本次使用的密钥");
        }
        try {
            Map<String, Object> body = new LinkedHashMap<>(Map.of(
                    "model", model(), "stream", false, "temperature", 0.1, "max_tokens", 8192,
                    "response_format", Map.of("type", "json_object"),
                    "messages", List.of(Map.of("role", "system", "content", system),
                            Map.of("role", "user", "content", input))));
            String host = URI.create(properties.deepseek().baseUrl()).getHost();
            if ("api.deepseek.com".equalsIgnoreCase(host)) body.put("thinking", Map.of("type", "disabled"));
            if ("api.siliconflow.cn".equalsIgnoreCase(host) || "api.siliconflow.com".equalsIgnoreCase(host)) {
                body.put("enable_thinking", false);
            }
            JsonNode response = web.post().uri("/chat/completions")
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + key.trim())
                    .bodyValue(body)
                    .retrieve().bodyToMono(JsonNode.class).block(Duration.ofSeconds(180));
            if (response == null || response.path("choices").isEmpty()) {
                throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "DeepSeek 未返回候选结果，请重试");
            }
            JsonNode choice = response.path("choices").get(0);
            if (!"stop".equals(choice.path("finish_reason").asText())) {
                throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "DeepSeek 输出未完整结束，请减少资料后重试");
            }
            String content = choice.path("message").path("content").asText("").trim();
            if (content.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "DeepSeek 返回空内容，请重试");
            JsonNode result = json.readTree(content);
            if (!result.isObject()) throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "DeepSeek 返回了无效的 JSON 对象");
            return result;
        } catch (WebClientResponseException failure) {
            String reason = switch (failure.getStatusCode().value()) {
                case 401, 403 -> "DeepSeek 密钥无效或没有模型访问权限";
                case 402 -> "DeepSeek 账户余额不足";
                case 429 -> "DeepSeek 请求限流，请稍后重试";
                default -> "DeepSeek 请求失败（HTTP " + failure.getStatusCode().value() + "），请检查模型和服务地址";
            };
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, reason);
        } catch (ResponseStatusException failure) {
            throw failure;
        } catch (Exception failure) {
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "DeepSeek 响应超时、网络不可用或 JSON 无效，请重试");
        }
    }
}
