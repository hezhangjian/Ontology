package com.hezhangjian.ontology.repo;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.hezhangjian.ontology.model.AiBuild;
import java.util.List;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Repository;
import org.springframework.web.server.ResponseStatusException;

@Repository
@RequiredArgsConstructor
public class AiBuildStore {
    private final SqlRepository jdbc;

    private final ObjectMapper json;

    public List<AiBuild> list(UUID ontologyId) {
        return jdbc.query("SELECT snapshot FROM control.ai_builds WHERE ontology_id=? ORDER BY updated_at DESC LIMIT 50",
                (row, index) -> read(row.getString(1)), ontologyId);
    }

    public AiBuild get(UUID ontologyId, String id) {
        return jdbc.query("SELECT snapshot FROM control.ai_builds WHERE ontology_id=? AND id=?",
                (row, index) -> read(row.getString(1)), ontologyId, id).stream().findFirst()
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "构建记录不存在"));
    }

    public void create(UUID ontologyId, AiBuild build) {
        jdbc.update("INSERT INTO control.ai_builds(id,ontology_id,revision,snapshot) VALUES (?,?,?,?)",
                build.getId(), ontologyId, build.getRevision(), write(build));
    }

    public void update(UUID ontologyId, AiBuild build, int expected) {
        int changed = jdbc.update("""
                UPDATE control.ai_builds SET revision=?,snapshot=?,updated_at=CURRENT_TIMESTAMP
                WHERE ontology_id=? AND id=? AND revision=?
                """, build.getRevision(), write(build), ontologyId, build.getId(), expected);
        if (changed == 0) throw new ResponseStatusException(HttpStatus.CONFLICT, "构建已在其他页面更新，请重新打开记录");
    }

    private AiBuild read(String value) {
        try {
            return json.readValue(value, AiBuild.class);
        } catch (JsonProcessingException failure) {
            throw new IllegalStateException("Cannot read stored ontology build", failure);
        }
    }

    private String write(AiBuild value) {
        try {
            return json.writeValueAsString(value);
        } catch (JsonProcessingException failure) {
            throw new IllegalStateException("Cannot serialize ontology build", failure);
        }
    }
}
