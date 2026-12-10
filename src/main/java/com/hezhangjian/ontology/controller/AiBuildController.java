package com.hezhangjian.ontology.controller;

import com.hezhangjian.ontology.api.AiBuildApi;
import com.hezhangjian.ontology.model.AiBuild;
import com.hezhangjian.ontology.model.AiBuildConfig;
import com.hezhangjian.ontology.model.AiBuildRevisionReq;
import com.hezhangjian.ontology.model.CreateAiBuildReq;
import com.hezhangjian.ontology.model.RefineAiBuildReq;
import com.hezhangjian.ontology.model.UpdateAiBuildReq;
import com.hezhangjian.ontology.service.AiBuildService;
import java.net.URI;
import java.util.List;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
public class AiBuildController implements AiBuildApi {
    private final AiBuildService service;

    @Override
    public ResponseEntity<AiBuild> completeAiBuild(String ontologyId, String buildId, AiBuildRevisionReq request) {
        return ResponseEntity.ok(service.complete(ontologyId, buildId, request.getRevision()));
    }

    @Override
    public ResponseEntity<AiBuild> createAiBuild(String ontologyId, CreateAiBuildReq request, String key) {
        AiBuild build = service.create(ontologyId, request, key);
        return ResponseEntity.created(URI.create("/api/v1/ontologies/" + ontologyId + "/ai-builds/" + build.getId())).body(build);
    }

    @Override
    public ResponseEntity<AiBuild> extractAiBuildInstances(String ontologyId, String buildId, AiBuildRevisionReq request, String key) {
        return ResponseEntity.ok(service.extract(ontologyId, buildId, request.getRevision(), key));
    }

    @Override
    public ResponseEntity<AiBuild> getAiBuild(String ontologyId, String buildId) {
        return ResponseEntity.ok(service.get(ontologyId, buildId));
    }

    @Override
    public ResponseEntity<AiBuildConfig> getAiBuildConfig(String ontologyId) {
        return ResponseEntity.ok(service.config(ontologyId));
    }

    @Override
    public ResponseEntity<List<AiBuild>> listAiBuilds(String ontologyId) {
        return ResponseEntity.ok(service.list(ontologyId));
    }

    @Override
    public ResponseEntity<AiBuild> refineAiBuild(String ontologyId, String buildId, RefineAiBuildReq request, String key) {
        return ResponseEntity.ok(service.refine(ontologyId, buildId, request, key));
    }

    @Override
    public ResponseEntity<AiBuild> updateAiBuild(String ontologyId, String buildId, UpdateAiBuildReq request) {
        return ResponseEntity.ok(service.update(ontologyId, buildId, request));
    }
}
