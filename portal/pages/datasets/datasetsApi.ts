import { ApiProblem } from '../data-connections/services/dataConnections';
import type { CreateDatasetInput, Dataset, DatasetFilter, DatasetMetric, DatasetPage, DatasetPreview, DatasetQueryResult, MappingPreview, UpdateDatasetInput } from './types';
import { activeOntologyId } from '../../features/ontology/ontologyContext';

const base = () => `/api/v1/ontologies/${activeOntologyId()}`;
export function datasetsApi() {
  async function response<T>(path: string, init: RequestInit = {}): Promise<{ data: T; etag?: string }> {
    const response = await fetch(`${base()}${path}`, { ...init, headers: { 'Content-Type': 'application/json', ...init.headers } });
    if (!response.ok) { const problem = await response.json().catch(() => ({ detail: '请求失败' })) as { detail?: string; requestId?: string }; throw new ApiProblem(problem.detail ?? '请求失败', problem.requestId, response.status); }
    if (response.status === 204) return { data: undefined as T, etag: response.headers.get('ETag') ?? undefined };
    return { data: await response.json() as T, etag: response.headers.get('ETag') ?? undefined };
  }
  async function request<T>(path: string, init: RequestInit = {}) {
    return (await response<T>(path, init)).data;
  }
  return {
    create: (body: CreateDatasetInput) => request<Dataset>('/datasets', { method: 'POST', body: JSON.stringify(body) }),
    get: (id: string) => request<Dataset>(`/datasets/${id}`),
    getForEdit: (id: string) => response<Dataset>(`/datasets/${id}`),
    list: (search = '') => request<DatasetPage>(`/datasets${search ? `?search=${encodeURIComponent(search)}` : ''}`),
    mappingPreview: (id: string, identityField: string, titleField: string) => request<MappingPreview>(`/datasets/${id}/mapping-preview?identityField=${encodeURIComponent(identityField)}&titleField=${encodeURIComponent(titleField)}`),
    materialize: (pipelineId: string, id?: string, name?: string, description?: string) => request<Dataset>(`/pipelines/${pipelineId}/materialize-dataset`, { method: 'POST', body: JSON.stringify({ description, id, name }) }),
    preview: (id: string, limit = 50, offset = 0) => request<DatasetPreview>(`/datasets/${id}/preview?limit=${limit}&offset=${offset}`),
    remove: (id: string) => request<void>(`/datasets/${id}`, { method: 'DELETE' }),
    query: (id: string, dimensions: string[], metrics: DatasetMetric[], filters: DatasetFilter[] = [], orderBy?: string, orderDirection = 'DESC', limit = 1000) => request<DatasetQueryResult>(`/datasets/${id}/query`, { method: 'POST', body: JSON.stringify({ dimensions, filters, limit, metrics, orderBy, orderDirection }) }),
    update: (id: string, etag: string, body: UpdateDatasetInput) => request<Dataset>(`/datasets/${id}`, { method: 'PATCH', headers: { 'If-Match': etag }, body: JSON.stringify(body) }),
  };
}
