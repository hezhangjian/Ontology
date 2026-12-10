export type BuildSource = {id: string; name: string; text: string};
export type BuildEvidence = {sourceId: string; quote: string; verified?: boolean};
export type BuildProperty = {
  id: string;
  name: string;
  type: string;
  primaryKey: boolean;
  required: boolean;
};
export type BuildCandidate = {
  id: string;
  name: string;
  description?: string;
  accepted: boolean;
  existing?: boolean;
  evidence?: BuildEvidence;
};
export type BuildObject = BuildCandidate & {properties: BuildProperty[]};
export type BuildRelation = BuildCandidate & {source: string; target: string};
export type BuildRule = BuildCandidate & {when: string; then: string};
export type BuildModel = {
  summary?: string;
  objects: BuildObject[];
  relations: BuildRelation[];
  rules: BuildRule[];
  questions: string[];
};
export type BuildInstance = BuildCandidate & {typeId: string; values: Record<string, unknown>};
export type BuildRelationInstance = BuildCandidate & {typeId: string; source: string; target: string};
export type BuildInstances = {objects: BuildInstance[]; relations: BuildRelationInstance[]};
export type BuildInput = {
  name: string;
  goal: string;
  mode: 'NEW' | 'EXTEND';
  extractTypes: boolean;
  extractInstances: boolean;
  sources: BuildSource[];
  chunkSize: number;
};
export type AiBuild = BuildInput & {
  id: string;
  ontologyId: string;
  status: 'MODEL_REVIEW' | 'INSTANCE_REVIEW' | 'COMPLETED';
  revision: number;
  provider: string;
  model: string;
  modelDraft: BuildModel;
  instances: BuildInstances;
  messages: {role: 'user' | 'assistant'; text: string}[];
  createdAt: string;
  updatedAt: string;
};
export type BuildConfig = {configured: boolean; model: string; provider: string; storage: 'MEMORY' | 'DATABASE'};
