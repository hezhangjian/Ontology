import {Background, Controls, Handle, MarkerType, Position, ReactFlow, type NodeProps, type Node} from '@xyflow/react';
import {Box} from 'lucide-react';
import {useMemo} from 'react';
import type {BuildModel, BuildObject} from '@/types/ai-build';
import '@xyflow/react/dist/style.css';

type ObjectNode = Node<{object: BuildObject; active: boolean}, 'buildObject'>;
function ObjectCard({data}: NodeProps<ObjectNode>) {
  return (
    <div
      className={`ab-graph-object ${data.active ? 'selected' : ''} ${data.object.accepted === false ? 'excluded' : ''}`}
    >
      <Handle position={Position.Left} type="target" />
      <div>
        <span className="ab-node-icon">
          <Box size={17} />
        </span>
        <strong>{data.object.name}</strong>
      </div>
      <small>{data.object.id}</small>
      <footer>
        {data.object.properties.length} 个属性 <span>{data.object.existing ? '已有类型' : '新增'}</span>
      </footer>
      <Handle position={Position.Right} type="source" />
    </div>
  );
}
const nodeTypes = {buildObject: ObjectCard};

export default function BuildGraph({
  model,
  selected,
  onSelect,
}: {
  model: BuildModel;
  selected: string;
  onSelect: (id: string) => void;
}) {
  const nodes = useMemo<ObjectNode[]>(
    () =>
      model.objects.map((object, index) => ({
        id: object.id,
        type: 'buildObject',
        position: {x: (index % 2) * 240, y: Math.floor(index / 2) * 150},
        data: {object, active: selected === object.id},
      })),
    [model.objects, selected]
  );
  const edges = useMemo(
    () =>
      model.relations.map((relation) => ({
        id: relation.id,
        source: relation.source,
        target: relation.target,
        label: relation.name,
        style: {
          stroke: relation.accepted === false ? '#c9ced9' : '#8c9fcd',
          strokeWidth: 1.5,
          strokeDasharray: relation.accepted === false ? '5 5' : undefined,
        },
        labelStyle: {fill: '#596681', fontSize: 11},
        labelBgStyle: {fill: '#f8faff', fillOpacity: 0.95},
        markerEnd: {type: MarkerType.ArrowClosed, color: '#8c9fcd'},
      })),
    [model.relations]
  );
  return (
    <div className="ab-graph" aria-label="本体模型图谱">
      <ReactFlow
        nodes={nodes}
        edges={edges}
        nodeTypes={nodeTypes}
        fitView
        fitViewOptions={{padding: 0.12}}
        nodesDraggable={false}
        nodesConnectable={false}
        onNodeClick={(_, node) => onSelect(node.id)}
        proOptions={{hideAttribution: true}}
        minZoom={0.3}
        maxZoom={1.5}
      >
        <Background color="#d5ddec" gap={20} size={1} />
        <Controls showInteractive={false} />
      </ReactFlow>
      <div className="ab-graph-caption">点击对象，核对定义与生成依据</div>
    </div>
  );
}
