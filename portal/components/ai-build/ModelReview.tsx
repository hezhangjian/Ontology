import {useState} from 'react';
import {Box, Check, FileText, GitBranch, List, Network, Quote, ShieldCheck, Sparkles} from 'lucide-react';
import type {BuildCandidate, BuildEvidence, BuildModel, BuildObject, BuildSource} from '@/types/ai-build';
import BuildGraph from './BuildGraph';

export function Evidence({
  item,
  sources,
  onChange,
}: {
  item: BuildCandidate;
  sources: BuildSource[];
  onChange?: (evidence: BuildEvidence) => void;
}) {
  if (item.existing)
    return (
      <div className="ab-evidence">
        <ShieldCheck size={16} /> 复用当前本体已有定义，本次只读。
      </div>
    );
  const evidence = item.evidence;
  const source = sources.find((value) => value.id === evidence?.sourceId);
  return (
    <div className="ab-evidence">
      <h4>
        <Quote size={15} /> 生成依据{' '}
        <span className={evidence?.verified ? 'verified' : 'unverified'}>
          {evidence?.verified ? '原文已核对' : '依据待核对'}
        </span>
      </h4>
      <blockquote>{evidence?.quote || '未提供原文依据，保存时将自动排除此项。'}</blockquote>
      <small>
        <FileText size={12} />
        {source?.name ?? '未匹配到资料'}
      </small>
      {source && (
        <details>
          <summary>查看资料全文</summary>
          <pre>{source.text}</pre>
        </details>
      )}
      {onChange && (
        <details>
          <summary>修正引用</summary>
          <label className="ab-field">
            来源资料
            <select
              value={evidence?.sourceId ?? ''}
              onChange={(event) => onChange({sourceId: event.target.value, quote: evidence?.quote ?? ''})}
            >
              <option value="">选择资料</option>
              {sources.map((value) => (
                <option value={value.id} key={value.id}>
                  {value.name}
                </option>
              ))}
            </select>
          </label>
          <label className="ab-field">
            原文片段
            <textarea
              rows={3}
              value={evidence?.quote ?? ''}
              onChange={(event) => onChange({sourceId: evidence?.sourceId ?? '', quote: event.target.value})}
            />
          </label>
        </details>
      )}
    </div>
  );
}

export default function ModelReview({
  model,
  sources,
  readonly,
  onChange,
}: {
  model: BuildModel;
  sources: BuildSource[];
  readonly: boolean;
  onChange: (model: BuildModel) => void;
}) {
  const [tab, setTab] = useState('graph');
  const [selected, setSelected] = useState('');
  const object = model.objects.find((value) => value.id === selected);
  function updateObject(id: string, patch: Partial<BuildObject>) {
    const next = {...model, objects: model.objects.map((value) => (value.id === id ? {...value, ...patch} : value))};
    if (patch.accepted === false)
      next.relations = next.relations.map((relation) =>
        relation.source === id || relation.target === id ? {...relation, accepted: false} : relation
      );
    onChange(next);
  }
  return (
    <div className="ab-model-review">
      <div className="ab-tabs" role="tablist" aria-label="模型视图">
        {[
          [Network, 'graph', '图谱'],
          [List, 'objects', '对象'],
          [GitBranch, 'relations', '关系'],
          [ShieldCheck, 'rules', '规则与约束'],
          [Sparkles, 'questions', '推理问题'],
        ].map(([Icon, id, label]) => {
          const TabIcon = Icon as typeof Network;
          return (
            <button
              key={id as string}
              type="button"
              role="tab"
              aria-selected={tab === id}
              className={tab === id ? 'active' : ''}
              onClick={() => setTab(id as string)}
            >
              <TabIcon size={14} />
              {label as string}
            </button>
          );
        })}
      </div>
      {model.summary && <p className="ab-model-summary">{model.summary}</p>}
      {tab === 'graph' && <BuildGraph model={model} selected={selected} onSelect={setSelected} />}
      {tab === 'objects' && (
        <div className="ab-object-list">
          {model.objects.map((value) => (
            <button
              key={value.id}
              className={selected === value.id ? 'selected' : ''}
              onClick={() => setSelected(value.id)}
            >
              <Box size={18} />
              <span>
                <strong>{value.name}</strong>
                <small>
                  {value.id} · {value.properties.length} 个属性
                </small>
              </span>
              <span className={`ab-tag ${value.accepted === false ? 'muted' : 'green'}`}>
                {value.existing ? '已有' : value.accepted === false ? '已排除' : '采纳'}
              </span>
            </button>
          ))}
        </div>
      )}
      {(tab === 'graph' || tab === 'objects') && object && (
        <div className="ab-inspector">
          <div className="ab-inspector-title">
            <h3>
              <Box size={17} />
              {object.name}
            </h3>
            <label>
              <input
                type="checkbox"
                checked={object.accepted !== false}
                disabled={readonly || object.existing}
                onChange={(event) => updateObject(object.id, {accepted: event.target.checked})}
              />
              采纳此类型
            </label>
          </div>
          <div className="ab-inspector-columns">
            <div>
              <label className="ab-field">
                对象名称
                <input
                  value={object.name}
                  readOnly={readonly || object.existing}
                  onChange={(event) => updateObject(object.id, {name: event.target.value})}
                />
              </label>
              <label className="ab-field">
                业务定义
                <textarea
                  rows={2}
                  value={object.description ?? ''}
                  readOnly={readonly || object.existing}
                  onChange={(event) => updateObject(object.id, {description: event.target.value})}
                />
              </label>
              <div className="ab-properties">
                {object.properties.map((property, index) => (
                  <div key={property.id}>
                    <span>{property.primaryKey ? '◆' : '·'}</span>
                    <input
                      aria-label={`属性 ${property.id} 名称`}
                      value={property.name}
                      readOnly={readonly || object.existing}
                      onChange={(event) =>
                        updateObject(object.id, {
                          properties: object.properties.map((value, position) =>
                            position === index ? {...value, name: event.target.value} : value
                          ),
                        })
                      }
                    />
                    <code>{property.id}</code>
                    <small>
                      {property.type}
                      {property.primaryKey ? ' · 主键' : ''}
                    </small>
                  </div>
                ))}
              </div>
            </div>
            <Evidence
              item={object}
              sources={sources}
              onChange={readonly || object.existing ? undefined : (evidence) => updateObject(object.id, {evidence})}
            />
          </div>
        </div>
      )}
      {tab === 'relations' && (
        <div className="ab-review-list">
          {model.relations.length === 0 && <p className="ab-empty-small">资料中尚未发现可确认的关系。</p>}
          {model.relations.map((relation) => (
            <article key={relation.id}>
              <div className="ab-review-title">
                <label>
                  <input
                    type="checkbox"
                    checked={relation.accepted !== false}
                    disabled={
                      readonly ||
                      relation.existing ||
                      !model.objects.some((value) => value.id === relation.source && value.accepted !== false) ||
                      !model.objects.some((value) => value.id === relation.target && value.accepted !== false)
                    }
                    onChange={(event) =>
                      onChange({
                        ...model,
                        relations: model.relations.map((value) =>
                          value.id === relation.id ? {...value, accepted: event.target.checked} : value
                        ),
                      })
                    }
                  />
                  <strong>{relation.name}</strong>
                </label>
                <code>{relation.id}</code>
              </div>
              <p className="ab-relation-path">
                {model.objects.find((value) => value.id === relation.source)?.name} <span>→</span>{' '}
                {model.objects.find((value) => value.id === relation.target)?.name}
              </p>
              <p>{relation.description}</p>
              <Evidence item={relation} sources={sources} />
            </article>
          ))}
        </div>
      )}
      {tab === 'rules' && (
        <div className="ab-review-list">
          <p className="ab-hint">将业务条件与结论保留为语义规则，供后续推理使用；本次不会部署为执行规则。</p>
          {model.rules.length === 0 && <p className="ab-empty-small">资料未提供明确规则。可补充业务约束后重新生成。</p>}
          {model.rules.map((rule) => (
            <article key={rule.id}>
              <div className="ab-review-title">
                <label>
                  <input
                    type="checkbox"
                    checked={rule.accepted !== false}
                    disabled={readonly}
                    onChange={(event) =>
                      onChange({
                        ...model,
                        rules: model.rules.map((value) =>
                          value.id === rule.id ? {...value, accepted: event.target.checked} : value
                        ),
                      })
                    }
                  />
                  <strong>{rule.name}</strong>
                </label>
                <ShieldCheck size={16} />
              </div>
              <label className="ab-field">
                当 · 条件
                <textarea
                  rows={2}
                  value={rule.when}
                  readOnly={readonly}
                  onChange={(event) =>
                    onChange({
                      ...model,
                      rules: model.rules.map((value) =>
                        value.id === rule.id ? {...value, when: event.target.value} : value
                      ),
                    })
                  }
                />
              </label>
              <label className="ab-field">
                则 · 结论 / 建议
                <textarea
                  rows={2}
                  value={rule.then}
                  readOnly={readonly}
                  onChange={(event) =>
                    onChange({
                      ...model,
                      rules: model.rules.map((value) =>
                        value.id === rule.id ? {...value, then: event.target.value} : value
                      ),
                    })
                  }
                />
              </label>
              <Evidence item={rule} sources={sources} />
            </article>
          ))}
        </div>
      )}
      {tab === 'questions' && (
        <div className="ab-questions">
          <h3>这个本体要帮助 AI 回答什么？</h3>
          <p>以下是目标问题，尚未执行推理评估。</p>
          {model.questions.map((question, index) => (
            <div key={index}>
              <span>{String(index + 1).padStart(2, '0')}</span>
              <p>{question}</p>
            </div>
          ))}
          <small>
            <Check size={14} /> 审核时请检查：概念、关系和规则是否足以支撑这些问题。
          </small>
        </div>
      )}
    </div>
  );
}
