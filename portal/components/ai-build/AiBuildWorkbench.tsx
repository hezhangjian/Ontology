import {useEffect, useMemo, useRef, useState} from 'react';
import {
  ArrowDownToLine,
  ArrowLeft,
  ArrowRight,
  ArrowUp,
  BookOpen,
  Check,
  CheckCircle2,
  ChevronDown,
  CircleHelp,
  Clock3,
  Database,
  FileText,
  GitBranch,
  History,
  KeyRound,
  Layers3,
  LoaderCircle,
  MessageSquare,
  Plus,
  Save,
  Settings2,
  ShieldCheck,
  Sparkles,
  Target,
  Trash2,
  Upload,
  X,
} from 'lucide-react';
import {aiBuildApi, readBuildFile} from '@/api/ai-build';
import type {AiBuild, BuildConfig, BuildInput, BuildInstances, BuildModel, BuildSource} from '@/types/ai-build';
import InstanceReview from './InstanceReview';
import ModelReview from './ModelReview';
import {equipmentSample, initialBuild} from './sample';
import './AiBuildWorkbench.css';

const steps = [
  {title: '场景定义', subtitle: '明确业务目标与构建范围', icon: Target},
  {title: '资料准备', subtitle: '添加业务知识与事实依据', icon: FileText},
  {title: '资料处理', subtitle: '预览解析文本与分块策略', icon: Settings2},
  {title: '模型生成与审核', subtitle: '概念、关系、规则与推理目标', icon: GitBranch},
  {title: '实例抽取与审核', subtitle: '按确认后的模型提取业务事实', icon: Database},
  {title: '完成构建', subtitle: '保存本体草稿与可追溯的构建记录', icon: CheckCircle2},
];
const labels = {MODEL_REVIEW: '待模型审核', INSTANCE_REVIEW: '待实例审核', COMPLETED: '已完成'};
const nextStep = (build: AiBuild) => (build.status === 'MODEL_REVIEW' ? 3 : build.status === 'INSTANCE_REVIEW' ? 4 : 5);

export default function AiBuildWorkbench({
  ontologyId,
  navigate,
}: {
  ontologyId: string;
  navigate: (path: string) => void;
}) {
  const api = useMemo(() => aiBuildApi(ontologyId), [ontologyId]);
  const [config, setConfig] = useState<BuildConfig>();
  const [input, setInput] = useState<BuildInput>(initialBuild);
  const [build, setBuild] = useState<AiBuild>();
  const [model, setModel] = useState<BuildModel>();
  const [instances, setInstances] = useState<BuildInstances>();
  const [history, setHistory] = useState<AiBuild[]>([]);
  const [step, setStep] = useState(0);
  const [busy, setBusy] = useState('');
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const [chat, setChat] = useState('');
  const [key, setKey] = useState('');
  const [keyOpen, setKeyOpen] = useState(false);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [pasteOpen, setPasteOpen] = useState(false);
  const [pasteName, setPasteName] = useState('业务资料');
  const [pasteText, setPasteText] = useState('');
  const [preview, setPreview] = useState('');
  const [planningMessages, setPlanningMessages] = useState<{role: 'user' | 'assistant'; text: string}[]>([]);
  const fileInput = useRef<HTMLInputElement>(null);
  const messagesEnd = useRef<HTMLDivElement>(null);
  const locked = !!build || !!busy;
  const extracting = busy.includes('抽取实例') || busy === '正在确认模型';
  const current = extracting ? 4 : build ? nextStep(build) : busy ? 3 : step;
  const sources = build?.sources ?? input.sources;
  const source = sources.find((value) => value.id === preview) ?? sources[0];
  const totalCharacters = sources.reduce((sum, value) => sum + value.text.length, 0);
  const chunks = sources.reduce(
    (sum, value) => sum + Math.ceil(value.text.length / (build?.chunkSize ?? input.chunkSize)),
    0
  );
  const dirty =
    !!build &&
    (JSON.stringify(model) !== JSON.stringify(build.modelDraft) ||
      JSON.stringify(instances) !== JSON.stringify(build.instances));
  const messages = build?.messages ?? planningMessages;

  useEffect(() => {
    let active = true;
    Promise.all([api.config(), api.list()])
      .then(([settings, list]) => {
        if (!active) return;
        setConfig(settings);
        setHistory(list);
        const id = new URLSearchParams(window.location.search).get('build');
        if (id)
          api
            .get(id)
            .then((value) => {
              if (active) receive(value);
            })
            .catch((failure: Error) => {
              if (active) setError(failure.message);
            });
      })
      .catch((failure: Error) => {
        if (active) setError(failure.message);
      });
    return () => {
      active = false;
    };
  }, [api]);
  useEffect(() => {
    const panel = messagesEnd.current?.parentElement;
    panel?.scrollTo({top: panel.scrollHeight, behavior: 'smooth'});
  }, [messages.length, busy]);
  useEffect(() => {
    const guard = (event: BeforeUnloadEvent) => {
      if (dirty || busy) event.preventDefault();
    };
    window.addEventListener('beforeunload', guard);
    return () => window.removeEventListener('beforeunload', guard);
  }, [dirty, busy]);
  useEffect(() => {
    const close = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setHistoryOpen(false);
        setPasteOpen(false);
      }
    };
    window.addEventListener('keydown', close);
    return () => window.removeEventListener('keydown', close);
  }, []);

  function receive(value: AiBuild) {
    setBuild(value);
    setModel(value.modelDraft);
    setInstances(value.instances);
    setStep(nextStep(value));
    setHistory((items) => [value, ...items.filter((item) => item.id !== value.id)]);
    window.history.replaceState({}, '', `/ontology/ai-build?build=${value.id}`);
  }
  async function run(label: string, action: () => Promise<void>) {
    if (busy) return;
    setBusy(label);
    setError('');
    setNotice('');
    try {
      await action();
    } catch (failure) {
      setError(failure instanceof Error ? failure.message : '操作未完成，请重试');
      if (build) setStep(nextStep(build));
    } finally {
      setBusy('');
    }
  }
  async function saveReview(): Promise<AiBuild> {
    if (!build) throw new Error('请先生成模型');
    if (!dirty) return build;
    const value = await api.save(
      build,
      build.status === 'MODEL_REVIEW' ? model : undefined,
      build.status === 'INSTANCE_REVIEW' ? instances : undefined
    );
    receive(value);
    return value;
  }
  function start() {
    if (!input.name.trim() || !input.goal.trim()) {
      setError('请先填写构建名称和业务目标');
      setStep(0);
      return;
    }
    if (!input.sources.length) {
      setError('请先准备至少一份资料');
      setStep(1);
      return;
    }
    if (!input.extractTypes && !input.extractInstances) {
      setError('请至少选择一项抽取内容');
      return;
    }
    if (!config?.configured && !key.trim()) {
      setError('请先配置 DeepSeek 密钥');
      setKeyOpen(true);
      return;
    }
    setStep(3);
    void run('DeepSeek 正在分析资料并生成模型', async () => receive(await api.create(input, key)));
  }
  function addSources(added: BuildSource[]) {
    const all = [...input.sources, ...added];
    if (all.length > 8 || all.reduce((sum, value) => sum + value.text.length, 0) > 60000)
      throw new Error('每次最多 8 份资料、共 60,000 字符');
    setInput((value) => ({...value, sources: all}));
    setPreview(added[0]?.id ?? '');
  }
  function newBuild() {
    setBuild(undefined);
    setModel(undefined);
    setInstances(undefined);
    setInput(initialBuild);
    setStep(0);
    setError('');
    setNotice('');
    setPlanningMessages([]);
    setPreview('');
    setChat('');
    window.history.replaceState({}, '', '/ontology/ai-build');
  }
  function sample() {
    setInput(structuredClone(equipmentSample));
    setStep(0);
    setPreview('manual');
    setError('');
    setNotice('已填入两份演示资料。点击“生成模型草稿”将调用真实 DeepSeek API。');
  }
  function exportBuild() {
    if (!build) return;
    const url = URL.createObjectURL(
      new Blob([JSON.stringify({...build, modelDraft: model, instances, hasUnsavedEdits: dirty}, null, 2)], {
        type: 'application/json',
      })
    );
    const anchor = document.createElement('a');
    anchor.href = url;
    anchor.download = `ontology-build-${build.id}.json`;
    anchor.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }
  function send() {
    const instruction = chat.trim();
    if (!instruction || busy) return;
    if (!build) {
      setInput((value) => ({...value, goal: `${value.goal}${value.goal ? '\n' : ''}${instruction}`}));
      setPlanningMessages((items) => [
        ...items,
        {role: 'user', text: instruction},
        {role: 'assistant', text: '已将这段补充加入业务目标。生成模型时，会与资料一起交给 DeepSeek。'},
      ]);
      setChat('');
      setStep(0);
      return;
    }
    void run('DeepSeek 正在调整模型', async () => {
      const value = await saveReview();
      receive(await api.refine(value, instruction, key));
      setChat('');
    });
  }
  const modelCount = (field: 'objects' | 'relations' | 'rules') =>
    model?.[field].filter((value) => value.accepted !== false).length ?? 0;

  return (
    <section className="ai-build">
      <header className="ab-header">
        <div className="ab-header-main">
          <button
            className="ab-icon-button"
            aria-label="返回本体管理"
            disabled={!!busy || dirty}
            onClick={() => navigate('/ontology')}
          >
            <ArrowLeft size={18} />
          </button>
          <span className="ab-header-symbol">
            <Sparkles size={20} />
          </span>
          <div>
            <h1>
              AI 自动构建本体{' '}
              <span className={`ab-tag ${build?.status === 'COMPLETED' ? 'green' : ''}`}>
                {busy ? '构建中' : build ? labels[build.status] : '新建构建'}
              </span>
            </h1>
            <p>{build?.name || '从业务知识，走向可理解、可推理的本体'}</p>
          </div>
        </div>
        <div className="ab-header-actions">
          <button className="ab-button" disabled={!!busy || dirty} onClick={() => setHistoryOpen(true)}>
            <History size={15} />
            构建记录{history.length > 0 && <span>{history.length}</span>}
          </button>
          {build && (
            <button className="ab-button" onClick={exportBuild}>
              <ArrowDownToLine size={15} />
              导出
            </button>
          )}
          <button className="ab-button" onClick={() => setKeyOpen(!keyOpen)} aria-label="模型连接设置">
            <Settings2 size={15} />
          </button>
        </div>
      </header>
      {keyOpen && (
        <div className="ab-settings">
          <div>
            <strong>
              <KeyRound size={16} />
              DeepSeek 连接
            </strong>
            <p>
              {config?.configured ? '已读取服务端环境配置。' : '服务端尚未配置密钥。'}
              {config?.model && ` 模型：${config.model}`}
            </p>
          </div>
          <label className="ab-field">
            临时密钥（可选，仅保留在当前页面内存）
            <input
              type="password"
              value={key}
              autoComplete="off"
              placeholder="使用服务端配置"
              onChange={(event) => setKey(event.target.value)}
            />
          </label>
          <button className="ab-icon-button" aria-label="关闭连接设置" onClick={() => setKeyOpen(false)}>
            <X size={16} />
          </button>
        </div>
      )}
      {error && (
        <div className="ab-alert error" role="alert">
          <CircleHelp size={17} />
          <span>{error}</span>
          <button aria-label="关闭错误提示" onClick={() => setError('')}>
            <X size={14} />
          </button>
        </div>
      )}
      {notice && (
        <div className="ab-alert" role="status">
          <CheckCircle2 size={17} />
          <span>{notice}</span>
          <button aria-label="关闭提示" onClick={() => setNotice('')}>
            <X size={14} />
          </button>
        </div>
      )}
      <div className="ab-columns">
        <main className="ab-workflow">
          <div className="ab-workflow-intro">
            <div>
              <h2>构建工作流</h2>
              <p>每一步可追溯，在关键节点由你确认</p>
            </div>
            <span>
              <ShieldCheck size={14} />
              审核后保存
            </span>
          </div>
          <ol className="ab-steps">
            {steps.map(({title, subtitle, icon: Icon}, index) => {
              const done = build
                ? index < current || build.status === 'COMPLETED'
                : index < (busy.includes('DeepSeek') ? 3 : step);
              const disabled = (!build && index > 3) || (!!build && index > nextStep(build));
              const open = step === index;
              return (
                <li
                  key={title}
                  className={`${done ? 'done' : ''} ${index === current ? 'current' : ''} ${open ? 'expanded' : ''}`}
                >
                  <span className="ab-step-number">
                    {done ? <Check size={13} /> : String(index + 1).padStart(2, '0')}
                  </span>
                  <section className="ab-step-card">
                    <button
                      className="ab-step-heading"
                      disabled={disabled}
                      onClick={() => setStep(open ? -1 : index)}
                      aria-expanded={open}
                    >
                      <span className="ab-step-icon">
                        <Icon size={18} />
                      </span>
                      <span>
                        <strong>
                          {title}
                          {(index === 3 || index === 4) && <em>人工确认</em>}
                        </strong>
                        <small>
                          {index === 1 && sources.length
                            ? `${sources.length} 份资料 · ${totalCharacters.toLocaleString()} 字符`
                            : subtitle}
                        </small>
                      </span>
                      <span className="ab-step-state">
                        {busy && index === current ? (
                          <LoaderCircle className="ab-spin" size={15} />
                        ) : done ? (
                          '已完成'
                        ) : index === current ? (
                          build ? (
                            '待确认'
                          ) : (
                            '进行中'
                          )
                        ) : (
                          '待处理'
                        )}
                      </span>
                      <ChevronDown size={14} />
                    </button>
                    {open && (
                      <div className="ab-step-body">
                        {index === 0 && (
                          <>
                            <div className="ab-mode-grid">
                              <button
                                className={(build?.mode ?? input.mode) === 'NEW' ? 'selected' : ''}
                                disabled={locked}
                                onClick={() => setInput({...input, mode: 'NEW', extractTypes: true})}
                              >
                                <Sparkles size={20} />
                                <strong>从零构建</strong>
                                <small>从业务目标与资料发现本体</small>
                              </button>
                              <button
                                className={(build?.mode ?? input.mode) === 'EXTEND' ? 'selected' : ''}
                                disabled={locked}
                                onClick={() => setInput({...input, mode: 'EXTEND'})}
                              >
                                <Layers3 size={20} />
                                <strong>补充已有本体</strong>
                                <small>复用已有模型，新增类型或实例</small>
                              </button>
                            </div>
                            <label className="ab-field">
                              构建名称
                              <input
                                maxLength={32}
                                placeholder="例如：设备故障诊断"
                                value={build?.name ?? input.name}
                                readOnly={locked}
                                onChange={(event) => setInput({...input, name: event.target.value})}
                              />
                            </label>
                            <label className="ab-field">
                              业务目标 <span>希望 AI 理解什么、回答什么问题？</span>
                              <textarea
                                rows={4}
                                maxLength={4000}
                                placeholder="描述业务场景、核心概念、判断规则，以及希望支持的推理问题…"
                                value={build?.goal ?? input.goal}
                                readOnly={locked}
                                onChange={(event) => setInput({...input, goal: event.target.value})}
                              />
                            </label>
                            <div className="ab-scope">
                              <label>
                                <input
                                  type="checkbox"
                                  checked={build?.extractTypes ?? input.extractTypes}
                                  disabled={locked || input.mode === 'NEW'}
                                  onChange={(event) => setInput({...input, extractTypes: event.target.checked})}
                                />
                                <span>
                                  <strong>类型、关系与业务规则</strong>
                                  <small>
                                    {input.mode === 'EXTEND'
                                      ? '仅新增定义，已有模型保持只读'
                                      : '先生成可审核的本体模型'}
                                  </small>
                                </span>
                              </label>
                              <label>
                                <input
                                  type="checkbox"
                                  checked={build?.extractInstances ?? input.extractInstances}
                                  disabled={locked}
                                  onChange={(event) => setInput({...input, extractInstances: event.target.checked})}
                                />
                                <span>
                                  <strong>对象与关系实例</strong>
                                  <small>模型确认后，再提取业务事实</small>
                                </span>
                              </label>
                            </div>
                            {!build && (
                              <div className="ab-node-footer">
                                <button className="ab-text-button" disabled={!!busy} onClick={sample}>
                                  <BookOpen size={14} />
                                  使用设备故障示例
                                </button>
                                <button
                                  className="ab-button primary"
                                  disabled={!!busy || !input.name.trim() || !input.goal.trim()}
                                  onClick={() => setStep(1)}
                                >
                                  准备资料
                                  <ArrowRight size={14} />
                                </button>
                              </div>
                            )}
                          </>
                        )}
                        {index === 1 && (
                          <>
                            <div className="ab-source-toolbar">
                              <div>
                                <h3>让业务知识有据可循</h3>
                                <p>上传文档、手册或业务记录，也可以直接粘贴正文。</p>
                              </div>
                              <button className="ab-button" disabled={locked} onClick={() => setPasteOpen(true)}>
                                <Plus size={14} />
                                粘贴文本
                              </button>
                            </div>
                            <input
                              ref={fileInput}
                              type="file"
                              accept=".csv,.docx,.json,.md,.txt"
                              multiple
                              hidden
                              onChange={(event) => {
                                const files = Array.from(event.target.files ?? []);
                                event.target.value = '';
                                void run('正在读取资料', async () =>
                                  addSources(await Promise.all(files.map(readBuildFile)))
                                );
                              }}
                            />
                            {!locked && (
                              <button className="ab-upload" onClick={() => fileInput.current?.click()}>
                                <span>
                                  <Upload size={22} />
                                </span>
                                <strong>选择本地资料</strong>
                                <small>DOCX、TXT、Markdown、CSV、JSON · 每份 ≤ 2 MB</small>
                              </button>
                            )}
                            <div className="ab-sources">
                              {sources.map((value) => (
                                <div key={value.id}>
                                  <span className="ab-file-icon">
                                    <FileText size={19} />
                                  </span>
                                  <button
                                    className="ab-source-name"
                                    onClick={() => {
                                      setPreview(value.id);
                                      setStep(2);
                                    }}
                                  >
                                    <strong>{value.name}</strong>
                                    <small>{value.text.length.toLocaleString()} 字符 · 已解析</small>
                                  </button>
                                  <span className="ab-tag green">可用</span>
                                  {!locked && (
                                    <button
                                      className="ab-icon-button"
                                      aria-label={`移除 ${value.name}`}
                                      onClick={() =>
                                        setInput({
                                          ...input,
                                          sources: input.sources.filter((item) => item.id !== value.id),
                                        })
                                      }
                                    >
                                      <Trash2 size={14} />
                                    </button>
                                  )}
                                </div>
                              ))}
                            </div>
                            <div className="ab-node-footer">
                              <span className="ab-hint">
                                {sources.length} / 8 份资料 · {totalCharacters.toLocaleString()} / 60,000 字符
                              </span>
                              <button
                                className="ab-button primary"
                                disabled={!sources.length || !!busy}
                                onClick={() => setStep(2)}
                              >
                                预览处理结果
                                <ArrowRight size={14} />
                              </button>
                            </div>
                          </>
                        )}
                        {index === 2 && (
                          <>
                            <div className="ab-processing-stats">
                              <span>
                                <strong>{sources.length}</strong>已解析资料
                              </span>
                              <span>
                                <strong>{chunks}</strong>文本分块
                              </span>
                              <label>
                                分块长度
                                <select
                                  value={build?.chunkSize ?? input.chunkSize}
                                  disabled={locked}
                                  onChange={(event) => setInput({...input, chunkSize: Number(event.target.value)})}
                                >
                                  <option value={800}>800 字符</option>
                                  <option value={1600}>1,600 字符</option>
                                  <option value={3200}>3,200 字符</option>
                                </select>
                              </label>
                            </div>
                            {source && (
                              <div className="ab-text-preview">
                                <select
                                  aria-label="预览资料"
                                  value={source.id}
                                  onChange={(event) => setPreview(event.target.value)}
                                >
                                  {sources.map((value) => (
                                    <option key={value.id} value={value.id}>
                                      {value.name}
                                    </option>
                                  ))}
                                </select>
                                <pre>{source.text}</pre>
                              </div>
                            )}
                            <p className="ab-hint">
                              按字符分块，保留来源标识与原文。构建时所选资料将发送至已配置的 DeepSeek API。
                            </p>
                            {!build && (
                              <div className="ab-node-footer">
                                <button className="ab-text-button" onClick={() => setStep(1)} disabled={!!busy}>
                                  返回准备资料
                                </button>
                                <button
                                  className="ab-button primary"
                                  onClick={start}
                                  disabled={!!busy || !sources.length}
                                >
                                  <Sparkles size={15} />
                                  生成模型草稿
                                </button>
                              </div>
                            )}
                          </>
                        )}
                        {index === 3 && (
                          <>
                            {busy && (!model || busy.includes('调整模型')) ? (
                              <div className="ab-generating" role="status">
                                <span>
                                  <Sparkles size={28} />
                                </span>
                                <h3>{busy}</h3>
                                <p>
                                  正在识别业务概念、关系和规则，并整理原文依据。
                                  <br />
                                  结果返回后，会停在审核节点等你确认。
                                </p>
                                <div>
                                  <LoaderCircle size={15} className="ab-spin" />
                                  请求处理中，请保留当前页面
                                </div>
                              </div>
                            ) : model ? (
                              <>
                                <div className="ab-model-stats">
                                  <span>
                                    <strong>{modelCount('objects')}</strong>对象类型
                                  </span>
                                  <span>
                                    <strong>{modelCount('relations')}</strong>关系类型
                                  </span>
                                  <span>
                                    <strong>{modelCount('rules')}</strong>业务规则
                                  </span>
                                  <span className="ab-tag">草稿 v{build?.revision}</span>
                                </div>
                                <ModelReview
                                  model={model}
                                  sources={sources}
                                  readonly={!!busy || build?.status !== 'MODEL_REVIEW' || !build.extractTypes}
                                  onChange={setModel}
                                />
                                {build?.status === 'MODEL_REVIEW' && (
                                  <div className="ab-node-footer">
                                    <button
                                      className="ab-button"
                                      disabled={!dirty || !!busy}
                                      onClick={() =>
                                        void run('正在保存审核', async () => {
                                          await saveReview();
                                          setNotice('审核修改已保存，引用依据已重新校验');
                                        })
                                      }
                                    >
                                      <Save size={14} />
                                      保存修改
                                    </button>
                                    <button
                                      className="ab-button primary"
                                      disabled={!!busy || modelCount('objects') === 0}
                                      onClick={() =>
                                        void run(
                                          build.extractInstances ? 'DeepSeek 正在按已确认模型抽取实例' : '正在确认模型',
                                          async () => {
                                            const reviewed = await saveReview();
                                            setStep(4);
                                            receive(await api.extract(reviewed, key));
                                          }
                                        )
                                      }
                                    >
                                      <Check size={15} />
                                      {build.extractInstances ? '确认模型，抽取实例' : '确认模型'}
                                    </button>
                                  </div>
                                )}
                              </>
                            ) : (
                              <div className="ab-empty-small">
                                <Sparkles size={28} />
                                <h3>准备好资料，即可生成本体</h3>
                                <p>AI 会先生成模型草稿，在你审核后再继续抽取实例。</p>
                                <button className="ab-button primary" onClick={start} disabled={!!busy}>
                                  生成模型草稿
                                </button>
                              </div>
                            )}
                          </>
                        )}
                        {index === 4 && (
                          <>
                            {busy ? (
                              <div className="ab-generating" role="status">
                                <LoaderCircle size={28} className="ab-spin" />
                                <h3>{busy}</h3>
                                <p>仅按已确认的类型与关系提取事实，不新增模型定义。</p>
                              </div>
                            ) : (
                              build &&
                              instances &&
                              model && (
                                <>
                                  {build.extractInstances ? (
                                    <>
                                      <div className="ab-model-stats">
                                        <span>
                                          <strong>
                                            {instances.objects.filter((value) => value.accepted !== false).length}
                                          </strong>
                                          对象实例
                                        </span>
                                        <span>
                                          <strong>
                                            {instances.relations.filter((value) => value.accepted !== false).length}
                                          </strong>
                                          关系实例
                                        </span>
                                        <span className="ab-tag">待审核事实</span>
                                      </div>
                                      <InstanceReview
                                        instances={instances}
                                        model={model}
                                        sources={sources}
                                        readonly={build.status !== 'INSTANCE_REVIEW'}
                                        onChange={setInstances}
                                      />
                                    </>
                                  ) : (
                                    <p className="ab-hint">本次仅构建模型，已跳过实例抽取。</p>
                                  )}
                                  {build.status === 'INSTANCE_REVIEW' && (
                                    <div className="ab-node-footer">
                                      <button
                                        className="ab-button"
                                        disabled={!dirty || !!busy}
                                        onClick={() =>
                                          void run('正在保存审核', async () => {
                                            await saveReview();
                                            setNotice('实例审核已保存');
                                          })
                                        }
                                      >
                                        <Save size={14} />
                                        保存修改
                                      </button>
                                      <button
                                        className="ab-button primary"
                                        disabled={!!busy}
                                        onClick={() =>
                                          void run('正在保存本体草稿', async () =>
                                            receive(await api.complete(await saveReview()))
                                          )
                                        }
                                      >
                                        <CheckCircle2 size={15} />
                                        确认并保存构建
                                      </button>
                                    </div>
                                  )}
                                </>
                              )
                            )}
                          </>
                        )}
                        {index === 5 && build?.status === 'COMPLETED' && (
                          <div className="ab-completed">
                            <span>
                              <CheckCircle2 size={36} />
                            </span>
                            <h2>本次构建已完成</h2>
                            <p>业务知识已整理成可追溯的本体草稿</p>
                            <div className="ab-complete-stats">
                              <span>
                                <strong>{modelCount('objects')}</strong>对象类型
                              </span>
                              <span>
                                <strong>{modelCount('relations')}</strong>关系类型
                              </span>
                              <span>
                                <strong>
                                  {instances?.objects.filter((value) => value.accepted !== false).length ?? 0}
                                </strong>
                                采纳实例
                              </span>
                            </div>
                            <div className="ab-complete-note">
                              <Check size={15} />
                              <p>
                                新增对象与关系已保存到本体管理草稿。规则、实例及来源保存在构建记录中，可导出；尚未发布到在线图谱。
                              </p>
                            </div>
                            <div>
                              <button className="ab-button" onClick={exportBuild}>
                                <ArrowDownToLine size={15} />
                                导出完整结果
                              </button>
                              <button className="ab-button primary" onClick={() => navigate('/ontology')}>
                                查看本体模型
                                <ArrowRight size={15} />
                              </button>
                            </div>
                          </div>
                        )}
                      </div>
                    )}
                  </section>
                </li>
              );
            })}
          </ol>
          <div className="ab-storage-note">
            <Clock3 size={13} />
            {config?.storage === 'MEMORY'
              ? '本地演示使用内存数据库，重启服务会清空记录；需要保留时请导出结果。'
              : '构建记录保存于当前服务数据库，可从构建记录继续审核。'}
          </div>
        </main>
        <aside className="ab-conversation">
          <div className="ab-conversation-title">
            <span>
              <MessageSquare size={17} />
              <strong>构建助手</strong>
            </span>
            <span className="ab-model-badge">
              <i className={config?.configured || key ? 'connected' : ''} />
              DeepSeek
            </span>
          </div>
          <div className="ab-messages">
            <div className="ab-welcome">
              <span className="ab-assistant-avatar">
                <Sparkles size={18} />
              </span>
              <h3>一起把业务知识变成本体</h3>
              <p>从你要解决的问题出发，识别概念、关系和判断规则。每项生成结果都可以回到原文核对。</p>
              <div>
                <Target size={15} />
                <span>先明确业务目标</span>
              </div>
              <div>
                <GitBranch size={15} />
                <span>再理解概念与规则</span>
              </div>
              <div>
                <ShieldCheck size={15} />
                <span>由你审核和确认</span>
              </div>
            </div>
            {!build && !input.sources.length && (
              <button className="ab-sample-card" onClick={sample} disabled={!!busy}>
                <span>
                  <BookOpen size={17} />
                  从示例开始
                  <ArrowRight size={14} />
                </span>
                <strong>设备故障诊断</strong>
                <p>
                  维修手册 + 现场工单
                  <br />
                  从故障现象追溯原因与处理建议
                </p>
                <small>仅填入示例资料，点击生成后调用真实模型</small>
              </button>
            )}
            {messages.map((message, index) => (
              <div key={index} className={`ab-message ${message.role}`}>
                {message.role === 'assistant' && (
                  <span className="ab-assistant-avatar">
                    <Sparkles size={13} />
                  </span>
                )}
                <div>
                  <small>{message.role === 'assistant' ? '构建助手' : '你'}</small>
                  <p>{message.text}</p>
                </div>
              </div>
            ))}
            {busy && (
              <div className="ab-chat-working" role="status">
                <LoaderCircle size={15} className="ab-spin" />
                {busy}…
              </div>
            )}
            <div ref={messagesEnd} />
          </div>
          <div className="ab-composer-area">
            {build?.status === 'MODEL_REVIEW' && build.extractTypes && (
              <div className="ab-suggestions">
                <button
                  disabled={!!busy}
                  onClick={() => setChat('请区分具体设备和设备型号，检查它们是否应当分别建模，并保留原文依据。')}
                >
                  区分设备与型号
                </button>
                <button
                  disabled={!!busy}
                  onClick={() =>
                    setChat('请检查故障原因是否有原文依据，将尚未确认的原因保留为待澄清问题，不要作为事实。')
                  }
                >
                  检查事实与推断
                </button>
              </div>
            )}
            <div className="ab-composer">
              <textarea
                aria-label="构建对话"
                value={chat}
                onChange={(event) => setChat(event.target.value)}
                maxLength={4000}
                rows={3}
                disabled={!!busy || (!!build && (build.status !== 'MODEL_REVIEW' || !build.extractTypes))}
                placeholder={
                  build?.status === 'COMPLETED'
                    ? '本次构建已完成，可发起新的构建'
                    : build?.status === 'INSTANCE_REVIEW'
                      ? '模型已确认，请在左侧审核实例'
                      : '补充业务背景，或告诉我需要怎样调整…'
                }
                onKeyDown={(event) => {
                  if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
                    event.preventDefault();
                    send();
                  }
                }}
              />
              <div>
                <span>{sources.length ? `${sources.length} 份资料已就绪` : '支持对话补充需求'}</span>
                <button
                  aria-label="发送构建需求"
                  onClick={send}
                  disabled={
                    !chat.trim() || !!busy || (!!build && (build.status !== 'MODEL_REVIEW' || !build.extractTypes))
                  }
                >
                  <ArrowUp size={17} />
                </button>
              </div>
            </div>
            <p>模型结果需人工核对 · Enter 发送</p>
            {build && (
              <button className="ab-new-build" disabled={!!busy || dirty} onClick={newBuild}>
                <Plus size={14} />
                新建一次构建
              </button>
            )}
          </div>
        </aside>
      </div>
      {historyOpen && (
        <div className="ab-modal-backdrop" onClick={() => setHistoryOpen(false)}>
          <section
            role="dialog"
            aria-modal="true"
            aria-label="构建记录"
            className="ab-modal"
            onClick={(event) => event.stopPropagation()}
          >
            <header>
              <h2>构建记录</h2>
              <button className="ab-icon-button" aria-label="关闭构建记录" onClick={() => setHistoryOpen(false)}>
                <X size={18} />
              </button>
            </header>
            {history.length ? (
              history.map((value) => (
                <button
                  className="ab-history-item"
                  key={value.id}
                  onClick={() => {
                    void run('正在读取构建', async () => receive(await api.get(value.id)));
                    setHistoryOpen(false);
                  }}
                >
                  <span>
                    <strong>{value.name}</strong>
                    <small>
                      {new Date(value.updatedAt).toLocaleString('zh-CN')} · {value.model}
                    </small>
                  </span>
                  <span className={`ab-tag ${value.status === 'COMPLETED' ? 'green' : ''}`}>
                    {labels[value.status]}
                  </span>
                  <ArrowRight size={15} />
                </button>
              ))
            ) : (
              <p className="ab-empty-small">还没有构建记录。从一组业务资料开始吧。</p>
            )}
          </section>
        </div>
      )}
      {pasteOpen && (
        <div className="ab-modal-backdrop">
          <section role="dialog" aria-modal="true" aria-label="添加文本资料" className="ab-modal">
            <header>
              <h2>添加文本资料</h2>
              <button className="ab-icon-button" aria-label="关闭文本资料" onClick={() => setPasteOpen(false)}>
                <X size={18} />
              </button>
            </header>
            <label className="ab-field">
              资料名称
              <input value={pasteName} maxLength={240} onChange={(event) => setPasteName(event.target.value)} />
            </label>
            <label className="ab-field">
              正文
              <textarea
                value={pasteText}
                maxLength={60000}
                onChange={(event) => setPasteText(event.target.value)}
                rows={12}
                placeholder="粘贴业务文档、规则说明或事实记录…"
              />
            </label>
            <footer>
              <button className="ab-button" onClick={() => setPasteOpen(false)}>
                取消
              </button>
              <button
                className="ab-button primary"
                disabled={!pasteName.trim() || !pasteText.trim()}
                onClick={() => {
                  try {
                    addSources([
                      {
                        id: `s${crypto.randomUUID().replaceAll('-', '').slice(0, 20)}`,
                        name: pasteName.trim(),
                        text: pasteText.trim(),
                      },
                    ]);
                    setPasteOpen(false);
                    setPasteText('');
                  } catch (failure) {
                    setError((failure as Error).message);
                    setPasteOpen(false);
                  }
                }}
              >
                添加资料
              </button>
            </footer>
          </section>
        </div>
      )}
    </section>
  );
}
