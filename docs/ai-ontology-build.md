# AI 自动构建本体

入口：左侧「本体 → AI 自动构建」，地址 `/ontology/ai-build`。

实现参考《DataArts AI自动构建本体设计方案202610v0.6》和 `dataarts-preview` 的纵向工作流、构建对话及分阶段审核交互。

## 运行

使用已有 Java 25、Maven 和 pnpm 环境：

```bash
export DEEPSEEK_API_KEY='your-key'
export DEEPSEEK_BASE_URL='https://api.deepseek.com'
export DEEPSEEK_MODEL='deepseek-flash'
pnpm dev:all
```

也可在本地 `docker/.env` 配置同名变量。`DEEPSEEK_API_BASE` 可作为服务地址的备用环境变量；`DEEPSEEK_BASE_URL` 优先。
使用兼容服务时，地址及模型名称必须属于同一服务。例如 SiliconFlow 对应 `https://api.siliconflow.cn/v1` 和 `deepseek-ai/DeepSeek-V3.2`。

密钥在服务端使用，不写入构建记录、前端构建产物或导出文件。页面的临时密钥仅保存在组件内存，并通过 `X-DeepSeek-Key` 请求头交给后端；刷新页面后清除。

已有后端占用默认端口时，可分别设置 `SERVER_PORT=4243` 和 `ONTOLOGY_BACKEND_URL=http://localhost:4243` 启动后端与 Vite。

## 操作流程

1. 选择或新建一个本体，填写构建名称与业务目标，明确希望支持的业务推理问题。
2. 选择「从零构建」或「补充已有本体」。新增模型与实例可以分别选择；从零构建必须生成模型。
3. 上传 DOCX、TXT、Markdown、CSV 或 JSON，或粘贴正文。DOCX 在浏览器解析正文及表格文字，当前不解析图片、批注、页眉或扫描件。
4. 预览原文并选择分块长度。每次最多 8 份资料、合计 60,000 字符，单个上传文件不超过 2 MB。
5. 调用 DeepSeek 生成对象类型、属性、关系、语义规则与目标问题。可以切换图谱、对象、关系、规则和推理问题视图；修改名称、定义和规则，采纳或排除候选，核对及修正引用。
6. 可通过对话要求 DeepSeek 调整整个模型草稿。模型确认后，再调用 DeepSeek 按已采纳模型抽取对象和关系实例。
7. 审核实例属性及原文来源，点击「确认并保存构建」。新增对象和关系作为 `DRAFT` 进入现有本体管理，来源卡片可以跳回本次构建记录。

「设备故障诊断」示例只填入两份虚构业务资料。点击生成后使用真实 API，不包含预置的生成结果，也不会在 API 失败时替换成模拟结果。

## 结果与边界

- 已有对象与关系定义只读，增量构建不会修改它们；同名新增类型会在保存时报告冲突。
- 生成结果验证标识、主键、属性类型、关系端点及原文引用。原文无法匹配的候选自动标为未采纳；引用匹配只说明原文存在，不能替代对含义、推理或事实的人工判断。
- 模型确认后不可在同一次构建中继续改模型；实例审核仍支持修改属性值、采纳或排除。
- 保存同时写入新增类型草稿和构建完成状态，发生冲突时事务回滚；完成操作可以安全重复。编辑、生成修订与实例抽取均使用版本号检查，防止覆盖其他页面的修改。
- 语义规则、目标问题、对象实例、关系实例和原始资料保存在构建记录里，可导出完整 JSON。当前版本不部署规则、不执行推理评估、不将候选实例写入在线实例表或搜索／图存储，也不提供 OBS、OneDrive 或知识湖连接器。
- 本地 `local` 配置使用内存 H2，重启服务清空数据；页面明确提示导出。PostgreSQL 使用 `V2__ai_builds.sql` 保存构建记录。
- API 调用为同步请求，等待真实模型响应，最多 180 秒。模型错误、超时、截断及无效结构会明确返回错误，可以调整资料并重试。

## 代码与合同

- API 合同：`openapi/ontology.yaml` 的 `AiBuild` 标签。
- 前端：`portal/components/ai-build/`、`portal/api/ai-build.ts`、`portal/types/ai-build.ts`。
- 模型适配：`AiBuildModelClient`，使用 JSON 输出，处理空响应、截断及安全错误消息。
- 业务流程：`AiBuildService`、`AiBuildPrompts`、`AiBuildValidator`。
- 存储：`AiBuildStore` 保存完整构建快照，`AiBuildDraftWriter` 写入现有本体草稿表。
- 集成测试：`AiBuildApplicationTest` 覆盖审核顺序、原文校验、版本冲突、本体隔离、草稿保存及增量复用。

接口参数参考 [DeepSeek JSON 输出](https://api-docs.deepseek.com/guides/json_mode/) 和 [SiliconFlow Chat Completions](https://docs.siliconflow.cn/docs/api/chat-completions-post)。
