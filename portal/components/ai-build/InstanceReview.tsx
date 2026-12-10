import {useState} from 'react';
import type {BuildInstances, BuildModel, BuildSource} from '@/types/ai-build';
import {Evidence} from './ModelReview';

export default function InstanceReview({
  instances,
  model,
  sources,
  readonly,
  onChange,
}: {
  instances: BuildInstances;
  model: BuildModel;
  sources: BuildSource[];
  readonly: boolean;
  onChange: (value: BuildInstances) => void;
}) {
  const [selected, setSelected] = useState('');
  const item = instances.objects.find((value) => value.id === selected);
  function toggle(id: string, accepted: boolean) {
    onChange({
      objects: instances.objects.map((value) => (value.id === id ? {...value, accepted} : value)),
      relations: instances.relations.map((value) =>
        !accepted && (value.source === id || value.target === id) ? {...value, accepted: false} : value
      ),
    });
  }
  return (
    <div className="ab-instances">
      <div className="ab-table-scroll">
        <table>
          <thead>
            <tr>
              <th>采纳</th>
              <th>对象实例</th>
              <th>类型</th>
              <th>属性</th>
              <th>依据</th>
            </tr>
          </thead>
          <tbody>
            {instances.objects.map((value) => (
              <tr key={value.id} className={selected === value.id ? 'selected' : ''}>
                <td>
                  <input
                    type="checkbox"
                    aria-label={`采纳实例 ${value.name}`}
                    checked={value.accepted !== false}
                    disabled={readonly}
                    onChange={(event) => toggle(value.id, event.target.checked)}
                  />
                </td>
                <td>
                  <button className="ab-text-button" onClick={() => setSelected(value.id)}>
                    {value.name}
                  </button>
                  <small>{value.id}</small>
                </td>
                <td>{model.objects.find((object) => object.id === value.typeId)?.name}</td>
                <td>
                  <div className="ab-instance-values">
                    {Object.entries(value.values)
                      .slice(0, 4)
                      .map(([key, entry]) => (
                        <span key={key}>
                          {model.objects
                            .find((object) => object.id === value.typeId)
                            ?.properties.find((property) => property.id === key)?.name ?? key}
                          ：{String(entry)}
                        </span>
                      ))}
                  </div>
                </td>
                <td>
                  <button className="ab-text-button" onClick={() => setSelected(value.id)}>
                    {value.evidence?.verified ? '原文已核对' : '待核对'}
                  </button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        {instances.objects.length === 0 && (
          <p className="ab-empty-small">未抽取到满足模型约束的实例，可返回资料检查业务事实是否齐全。</p>
        )}
      </div>
      {item && (
        <div className="ab-inspector">
          <div className="ab-inspector-title">
            <h3>{item.name}</h3>
            <small>核对属性值与原文</small>
          </div>
          <div className="ab-inspector-columns">
            <div>
              {Object.entries(item.values).map(([key, value]) => (
                <label key={key} className="ab-field">
                  {model.objects
                    .find((object) => object.id === item.typeId)
                    ?.properties.find((property) => property.id === key)?.name ?? key}
                  <input
                    readOnly={readonly || typeof value === 'object'}
                    type={typeof value === 'number' ? 'number' : 'text'}
                    value={typeof value === 'object' ? JSON.stringify(value) : String(value)}
                    onChange={(event) =>
                      onChange({
                        ...instances,
                        objects: instances.objects.map((object) =>
                          object.id === item.id
                            ? {
                                ...object,
                                values: {
                                  ...object.values,
                                  [key]:
                                    typeof value === 'number'
                                      ? Number(event.target.value)
                                      : typeof value === 'boolean'
                                        ? event.target.value === 'true'
                                        : event.target.value,
                                },
                              }
                            : object
                        ),
                      })
                    }
                  />
                </label>
              ))}
            </div>
            <Evidence item={item} sources={sources} />
          </div>
        </div>
      )}
      {instances.relations.length > 0 && (
        <div className="ab-instance-relations">
          <h3>
            关系实例 <span>{instances.relations.length}</span>
          </h3>
          {instances.relations.map((relation) => (
            <details key={relation.id}>
              <summary>
                <label onClick={(event) => event.stopPropagation()}>
                  <input
                    aria-label={`采纳关系实例 ${relation.id}`}
                    type="checkbox"
                    checked={relation.accepted !== false}
                    disabled={
                      readonly ||
                      [relation.source, relation.target].some(
                        (id) => instances.objects.find((object) => object.id === id)?.accepted === false
                      )
                    }
                    onChange={(event) =>
                      onChange({
                        ...instances,
                        relations: instances.relations.map((value) =>
                          value.id === relation.id ? {...value, accepted: event.target.checked} : value
                        ),
                      })
                    }
                  />
                  {instances.objects.find((object) => object.id === relation.source)?.name}{' '}
                  <span> — {model.relations.find((value) => value.id === relation.typeId)?.name} → </span>{' '}
                  {instances.objects.find((object) => object.id === relation.target)?.name}
                </label>
              </summary>
              <Evidence item={relation} sources={sources} />
            </details>
          ))}
        </div>
      )}
    </div>
  );
}
