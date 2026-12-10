import type {AiBuild, BuildConfig, BuildInput, BuildInstances, BuildModel, BuildSource} from '@/types/ai-build';
import {strFromU8, unzipSync} from 'fflate';

export function aiBuildApi(ontologyId: string) {
  const base = `${import.meta.env.VITE_API_BASE_URL ?? ''}/api/v1/ontologies/${encodeURIComponent(ontologyId)}/ai-builds`;
  async function request<T>(path: string, method = 'GET', body?: unknown, key?: string): Promise<T> {
    const response = await fetch(base + path, {
      method,
      headers: {'Content-Type': 'application/json', ...(key ? {'X-DeepSeek-Key': key} : {})},
      ...(body ? {body: JSON.stringify(body)} : {}),
    });
    if (!response.ok) {
      const problem = (await response.json().catch(() => ({}))) as {detail?: string};
      throw new Error(problem.detail ?? `请求失败（${response.status}）`);
    }
    return response.json() as Promise<T>;
  }
  return {
    complete: (build: AiBuild) => request<AiBuild>(`/${build.id}/completion`, 'POST', {revision: build.revision}),
    config: () => request<BuildConfig>('/config'),
    create: (input: BuildInput, key: string) => request<AiBuild>('', 'POST', input, key),
    extract: (build: AiBuild, key: string) =>
      request<AiBuild>(`/${build.id}/instance-extractions`, 'POST', {revision: build.revision}, key),
    get: (id: string) => request<AiBuild>(`/${id}`),
    list: () => request<AiBuild[]>(''),
    refine: (build: AiBuild, instruction: string, key: string) =>
      request<AiBuild>(`/${build.id}/refinements`, 'POST', {revision: build.revision, instruction}, key),
    save: (build: AiBuild, modelDraft?: BuildModel, instances?: BuildInstances) =>
      request<AiBuild>(`/${build.id}`, 'PATCH', {revision: build.revision, modelDraft, instances}),
  };
}

export async function readBuildFile(file: File): Promise<BuildSource> {
  if (file.size > 2 * 1024 * 1024) throw new Error(`${file.name} 超过 2 MB，请拆分后上传`);
  let text: string;
  if (/\.docx$/i.test(file.name)) {
    const archive = unzipSync(new Uint8Array(await file.arrayBuffer()), {
      filter: (entry) => entry.name === 'word/document.xml' && entry.originalSize <= 2 * 1024 * 1024,
    });
    if (!archive['word/document.xml']) throw new Error('无法读取 Word 正文，文件可能过大或已加密');
    const document = new DOMParser().parseFromString(strFromU8(archive['word/document.xml']), 'application/xml');
    if (document.querySelector('parsererror')) throw new Error('Word 文档格式无效');
    text = Array.from(document.getElementsByTagNameNS('*', 'p'))
      .map((p) =>
        Array.from(p.getElementsByTagNameNS('*', 't'))
          .map((t) => t.textContent ?? '')
          .join('')
      )
      .join('\n');
  } else if (/\.(csv|json|md|txt)$/i.test(file.name)) {
    text = await file.text();
  } else throw new Error('当前支持 DOCX、TXT、Markdown、CSV 和 JSON 文件');
  if (!text.trim()) throw new Error(`${file.name} 没有可读取的正文`);
  if (text.length > 60000) throw new Error(`${file.name} 超过 60,000 字符，请缩小资料范围`);
  return {id: `s${crypto.randomUUID().replaceAll('-', '').slice(0, 20)}`, name: file.name, text: text.trim()};
}
