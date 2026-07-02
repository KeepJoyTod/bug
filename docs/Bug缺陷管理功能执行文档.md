# TestHub 专业 Bug 缺陷管理功能执行文档

## 1. 目标

在 TestHub 首页新增“Bug 缺陷管理”入口，并建设独立的缺陷管理模块，适配测试团队和研发团队的日常协作场景：

- 测试人员、研发人员均可提交 Bug。
- Bug 支持严重级别、优先级、所属项目、所属模块、所属迭代/版本、指派人、验证人、截止时间、复现步骤、附件等信息。
- 支持指派、修复中、待回归、回归通过、驳回、重新打开、关闭、批量指派、批量状态流转等生命周期管理。
- 支持按版本、模块、状态、人员、严重级别、优先级、时间范围筛选查询。
- 支持缺陷汇总报表、趋势报表、人员维度报表、测试报告导出。

## 2. 当前项目已验证依据

以下信息来自当前仓库文件读取，后续实施步骤基于这些已验证事实：

- 后端本地应用统一在 `backend/settings.py` 的 `LOCAL_APPS` 中注册，当前已有 `apps.users`、`apps.projects`、`apps.testcases`、`apps.reports`、`apps.versions` 等模块：`backend/settings.py:56`。
- 后端总路由集中在 `backend/urls.py`，现有 API 均挂载在 `/api/` 下，例如 `/api/projects/`、`/api/testcases/`、`/api/reports/`、`/api/versions/`：`backend/urls.py:19`。
- 项目模型 `Project` 已存在，并包含 `name`、`description`、`status`、`owner`、`members` 等字段：`apps/projects/models.py:5`。
- 项目成员模型 `ProjectMember` 已存在，角色包含 `owner`、`admin`、`developer`、`tester`、`viewer`：`apps/projects/models.py:31`。
- 版本模型 `Version` 已存在，并通过 `projects` 关联项目：`apps/versions/models.py:6`。
- 测试用例模型 `TestCase` 已存在，并已关联 `Project`、`Version`、`User`，可作为缺陷与测试资产打通的参考：`apps/testcases/models.py:7`。
- 首页路由 `/home` 已存在，组件为 `frontend/src/views/Home.vue`：`frontend/src/router/index.js:44`。
- 首页当前通过卡片入口进入各业务模块，卡片区域位于 `frontend/src/views/Home.vue`：`frontend/src/views/Home.vue:69`。
- 首页跳转映射集中在 `handleNavigate` 的 `routes` 对象：`frontend/src/views/Home.vue:256`。
- 前端布局侧边栏按 `currentModule` 切换菜单，AI、API、UI、APP 自动化模块均已采用模块化菜单结构：`frontend/src/layout/index.vue:16`。
- 前端 API 请求工具 `frontend/src/utils/api.js` 已设置 `baseURL: '/api'`：`frontend/src/utils/api.js:5`。
- 后端已有 `openpyxl`、`reportlab`、`pypdf`，可支持 Excel/PDF 报表导出：`requirements.txt:22`、`requirements.txt:130`、`requirements.txt:113`。
- 前端已有 `echarts`、`xlsx`，可支持缺陷图表和前端导出能力：`frontend/package.json:17`、`frontend/package.json:27`。

## 3. 推荐实施范围

### 3.1 后端新增模块

新增 Django app：

```bash
python manage.py startapp defects apps/defects
```

新增或调整文件：

- `apps/defects/apps.py`
- `apps/defects/models.py`
- `apps/defects/serializers.py`
- `apps/defects/views.py`
- `apps/defects/urls.py`
- `apps/defects/admin.py`
- `apps/defects/tests.py`
- `apps/defects/migrations/`
- `backend/settings.py`
- `backend/urls.py`

### 3.2 前端新增模块

新增或调整文件：

- `frontend/src/api/defects.js`
- `frontend/src/views/defects/DefectDashboard.vue`
- `frontend/src/views/defects/DefectList.vue`
- `frontend/src/views/defects/DefectDetail.vue`
- `frontend/src/views/defects/DefectForm.vue`
- `frontend/src/views/defects/DefectReport.vue`
- `frontend/src/router/index.js`
- `frontend/src/views/Home.vue`
- `frontend/src/layout/index.vue`
- `frontend/src/locales/lang/zh-cn/nav.js`
- `frontend/src/locales/lang/en/nav.js`
- 如需独立国际化文件，可新增 `frontend/src/locales/lang/zh-cn/defect.js`、`frontend/src/locales/lang/en/defect.js` 并在对应 `index.js` 中挂载。

## 4. 后端数据模型设计

### 4.1 缺陷主表 `Defect`

建议表名：`defects`

核心字段：

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `id` | BigAutoField | 主键 |
| `code` | CharField(32) | 缺陷编号，例如 `BUG-20260611-0001` |
| `title` | CharField(300) | 缺陷标题 |
| `description` | TextField | 缺陷描述 |
| `reproduce_steps` | TextField | 复现步骤 |
| `expected_result` | TextField | 预期结果 |
| `actual_result` | TextField | 实际结果 |
| `project` | ForeignKey(Project) | 所属项目 |
| `version` | ForeignKey(Version, null=True) | 所属迭代/版本 |
| `module` | CharField(120) | 所属模块，先用文本字段落地；后续可独立为模块表 |
| `severity` | CharField(20) | 严重级别 |
| `priority` | CharField(20) | 优先级 |
| `status` | CharField(30) | 生命周期状态 |
| `defect_type` | CharField(30) | 缺陷类型 |
| `source` | CharField(30) | 来源，例如手工测试、API 测试、UI 自动化、APP 自动化、生产反馈 |
| `reporter` | ForeignKey(User) | 提交人 |
| `assignee` | ForeignKey(User, null=True) | 当前处理人 |
| `verifier` | ForeignKey(User, null=True) | 回归验证人 |
| `resolver` | ForeignKey(User, null=True) | 修复人 |
| `related_testcase` | ForeignKey(TestCase, null=True) | 关联测试用例 |
| `resolved_at` | DateTimeField(null=True) | 解决时间 |
| `closed_at` | DateTimeField(null=True) | 关闭时间 |
| `due_at` | DateTimeField(null=True) | 期望修复时间 |
| `created_at` | DateTimeField | 创建时间 |
| `updated_at` | DateTimeField | 更新时间 |

严重级别建议：

- `blocker`：阻塞，核心流程不可用或系统不可用。
- `critical`：严重，主要功能异常或数据错误。
- `major`：一般，功能可用但存在明显问题。
- `minor`：轻微，体验、文案、样式等低影响问题。
- `suggestion`：建议，优化类问题。

优先级建议：

- `p0`：立即处理。
- `p1`：本迭代必须处理。
- `p2`：排期处理。
- `p3`：低优先级。

状态建议：

- `new`：新建。
- `assigned`：已指派。
- `in_progress`：修复中。
- `resolved`：已解决，待回归。
- `verified`：回归通过。
- `rejected`：已驳回。
- `reopened`：重新打开。
- `closed`：已关闭。

### 4.2 缺陷流转记录 `DefectTransition`

建议表名：`defect_transitions`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `defect` | ForeignKey(Defect) | 关联缺陷 |
| `from_status` | CharField(30) | 原状态 |
| `to_status` | CharField(30) | 目标状态 |
| `operator` | ForeignKey(User) | 操作人 |
| `comment` | TextField | 流转说明 |
| `created_at` | DateTimeField | 操作时间 |

### 4.3 缺陷评论 `DefectComment`

建议表名：`defect_comments`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `defect` | ForeignKey(Defect) | 关联缺陷 |
| `author` | ForeignKey(User) | 评论人 |
| `content` | TextField | 评论内容 |
| `created_at` | DateTimeField | 评论时间 |

### 4.4 缺陷附件 `DefectAttachment`

建议表名：`defect_attachments`

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `defect` | ForeignKey(Defect) | 关联缺陷 |
| `name` | CharField(255) | 附件名称 |
| `file` | FileField | 附件文件 |
| `uploaded_by` | ForeignKey(User) | 上传人 |
| `uploaded_at` | DateTimeField | 上传时间 |

### 4.5 可直接参考的模型骨架

```python
from django.db import models
from django.utils import timezone
from apps.projects.models import Project
from apps.testcases.models import TestCase
from apps.users.models import User
from apps.versions.models import Version


class Defect(models.Model):
    SEVERITY_CHOICES = [
        ("blocker", "阻塞"),
        ("critical", "严重"),
        ("major", "一般"),
        ("minor", "轻微"),
        ("suggestion", "建议"),
    ]

    PRIORITY_CHOICES = [
        ("p0", "P0"),
        ("p1", "P1"),
        ("p2", "P2"),
        ("p3", "P3"),
    ]

    STATUS_CHOICES = [
        ("new", "新建"),
        ("assigned", "已指派"),
        ("in_progress", "修复中"),
        ("resolved", "待回归"),
        ("verified", "回归通过"),
        ("rejected", "已驳回"),
        ("reopened", "重新打开"),
        ("closed", "已关闭"),
    ]

    TYPE_CHOICES = [
        ("functional", "功能缺陷"),
        ("ui", "界面缺陷"),
        ("compatibility", "兼容性缺陷"),
        ("performance", "性能缺陷"),
        ("security", "安全缺陷"),
        ("data", "数据缺陷"),
        ("other", "其他"),
    ]

    SOURCE_CHOICES = [
        ("manual", "手工测试"),
        ("api_testing", "API 测试"),
        ("ui_automation", "UI 自动化"),
        ("app_automation", "APP 自动化"),
        ("production", "生产反馈"),
    ]

    code = models.CharField(max_length=32, unique=True, verbose_name="缺陷编号")
    title = models.CharField(max_length=300, verbose_name="缺陷标题")
    description = models.TextField(blank=True, verbose_name="缺陷描述")
    reproduce_steps = models.TextField(blank=True, verbose_name="复现步骤")
    expected_result = models.TextField(blank=True, verbose_name="预期结果")
    actual_result = models.TextField(blank=True, verbose_name="实际结果")
    project = models.ForeignKey(Project, on_delete=models.CASCADE, related_name="defects", verbose_name="所属项目")
    version = models.ForeignKey(Version, on_delete=models.SET_NULL, null=True, blank=True, related_name="defects", verbose_name="所属版本")
    module = models.CharField(max_length=120, blank=True, verbose_name="所属模块")
    severity = models.CharField(max_length=20, choices=SEVERITY_CHOICES, default="major", verbose_name="严重级别")
    priority = models.CharField(max_length=20, choices=PRIORITY_CHOICES, default="p2", verbose_name="优先级")
    status = models.CharField(max_length=30, choices=STATUS_CHOICES, default="new", verbose_name="状态")
    defect_type = models.CharField(max_length=30, choices=TYPE_CHOICES, default="functional", verbose_name="缺陷类型")
    source = models.CharField(max_length=30, choices=SOURCE_CHOICES, default="manual", verbose_name="来源")
    reporter = models.ForeignKey(User, on_delete=models.CASCADE, related_name="reported_defects", verbose_name="提交人")
    assignee = models.ForeignKey(User, on_delete=models.SET_NULL, null=True, blank=True, related_name="assigned_defects", verbose_name="处理人")
    verifier = models.ForeignKey(User, on_delete=models.SET_NULL, null=True, blank=True, related_name="verify_defects", verbose_name="验证人")
    resolver = models.ForeignKey(User, on_delete=models.SET_NULL, null=True, blank=True, related_name="resolved_defects", verbose_name="修复人")
    related_testcase = models.ForeignKey(TestCase, on_delete=models.SET_NULL, null=True, blank=True, related_name="defects", verbose_name="关联用例")
    resolved_at = models.DateTimeField(null=True, blank=True, verbose_name="解决时间")
    closed_at = models.DateTimeField(null=True, blank=True, verbose_name="关闭时间")
    due_at = models.DateTimeField(null=True, blank=True, verbose_name="期望修复时间")
    created_at = models.DateTimeField(default=timezone.now, verbose_name="创建时间")
    updated_at = models.DateTimeField(auto_now=True, verbose_name="更新时间")

    class Meta:
        db_table = "defects"
        ordering = ["-created_at"]
```

## 5. 生命周期规则

### 5.1 单个缺陷流转

| 当前状态 | 允许动作 | 目标状态 | 推荐角色 |
| --- | --- | --- | --- |
| `new` | 指派 | `assigned` | 测试负责人、项目负责人 |
| `assigned` | 开始修复 | `in_progress` | 研发人员 |
| `in_progress` | 提交修复 | `resolved` | 研发人员 |
| `resolved` | 回归通过 | `verified` | 测试人员 |
| `verified` | 关闭 | `closed` | 测试人员、测试负责人 |
| `resolved` | 回归失败 | `reopened` | 测试人员 |
| `new`/`assigned`/`reopened` | 驳回 | `rejected` | 研发人员、项目负责人 |
| `rejected` | 重新打开 | `reopened` | 测试人员、测试负责人 |

### 5.2 批量处理规则

建议支持以下批量动作：

- 批量指派：更新 `assignee`，状态置为 `assigned`。
- 批量设置优先级：更新 `priority`。
- 批量设置版本：更新 `version`。
- 批量关闭：仅允许 `verified` 或 `rejected` 的缺陷进入 `closed`。
- 批量重新打开：仅允许 `closed`、`rejected` 的缺陷进入 `reopened`。

批量接口必须返回每条缺陷的处理结果，避免部分失败时前端无法定位原因。

## 6. 后端 API 设计

统一前缀建议：`/api/defects/`

### 6.1 路由

在 `backend/urls.py` 增加：

```python
path("api/defects/", include("apps.defects.urls")),
```

在 `apps/defects/urls.py` 中使用 DRF Router：

```python
from rest_framework.routers import DefaultRouter
from .views import DefectViewSet

router = DefaultRouter()
router.register(r"defects", DefectViewSet, basename="defects")

urlpatterns = router.urls
```

最终接口路径：

| 方法 | 路径 | 说明 |
| --- | --- | --- |
| `GET` | `/api/defects/defects/` | 缺陷列表 |
| `POST` | `/api/defects/defects/` | 创建缺陷 |
| `GET` | `/api/defects/defects/{id}/` | 缺陷详情 |
| `PATCH` | `/api/defects/defects/{id}/` | 更新缺陷 |
| `DELETE` | `/api/defects/defects/{id}/` | 删除缺陷，建议仅管理员可用 |
| `POST` | `/api/defects/defects/{id}/assign/` | 指派 |
| `POST` | `/api/defects/defects/{id}/resolve/` | 提交修复 |
| `POST` | `/api/defects/defects/{id}/verify/` | 回归通过 |
| `POST` | `/api/defects/defects/{id}/reject/` | 驳回 |
| `POST` | `/api/defects/defects/{id}/reopen/` | 重新打开 |
| `POST` | `/api/defects/defects/{id}/close/` | 关闭 |
| `POST` | `/api/defects/defects/bulk-action/` | 批量处理 |
| `GET` | `/api/defects/defects/summary/` | 缺陷汇总 |
| `GET` | `/api/defects/defects/trend/` | 缺陷趋势 |
| `GET` | `/api/defects/defects/export/` | 导出 Excel |
| `GET` | `/api/defects/defects/export-report/` | 导出测试报告 PDF |

### 6.2 查询参数

缺陷列表必须支持：

| 参数 | 说明 |
| --- | --- |
| `project` | 项目 ID |
| `version` | 版本 ID |
| `module` | 模块名称 |
| `status` | 缺陷状态 |
| `severity` | 严重级别 |
| `priority` | 优先级 |
| `reporter` | 提交人 ID |
| `assignee` | 当前处理人 ID |
| `verifier` | 验证人 ID |
| `created_after` | 创建开始时间 |
| `created_before` | 创建结束时间 |
| `search` | 标题、编号、描述关键字 |
| `ordering` | 排序字段，例如 `-created_at`、`priority` |

### 6.3 关键校验

- 创建缺陷时，`reporter` 取 `request.user`，不要信任前端传入。
- 指派时，`assignee` 必须存在，并建议校验其是否为项目成员。
- `version` 必须属于当前 `project`，因为 `Version` 当前通过 `projects` 多对多关联项目。
- `closed` 状态缺陷默认禁止直接编辑核心字段，仅允许重新打开。
- 流转接口必须写入 `DefectTransition`。
- 批量处理使用数据库事务，单条失败时返回失败原因；如业务要求“全部成功或全部失败”，则统一回滚。

## 7. 前端页面设计

### 7.1 首页入口

在 `frontend/src/views/Home.vue` 的卡片区域增加“Bug 缺陷管理”卡片：

- 标题：`Bug 缺陷管理`
- 描述：`缺陷提交、指派、回归验证、关闭和报表分析`
- 图标：建议使用 Element Plus 图标 `WarningFilled` 或 `Tickets`
- 点击跳转：`/defects/dashboard`

在 `handleNavigate` 的 `routes` 中增加：

```js
"defects": "/defects/dashboard"
```

### 7.2 路由

在 `frontend/src/router/index.js` 增加：

```js
{
  path: "/defects",
  component: Layout,
  meta: { requiresAuth: true },
  children: [
    {
      path: "",
      redirect: "dashboard"
    },
    {
      path: "dashboard",
      name: "DefectDashboard",
      component: () => import("@/views/defects/DefectDashboard.vue")
    },
    {
      path: "list",
      name: "DefectList",
      component: () => import("@/views/defects/DefectList.vue")
    },
    {
      path: "create",
      name: "DefectCreate",
      component: () => import("@/views/defects/DefectForm.vue")
    },
    {
      path: ":id",
      name: "DefectDetail",
      component: () => import("@/views/defects/DefectDetail.vue")
    },
    {
      path: ":id/edit",
      name: "DefectEdit",
      component: () => import("@/views/defects/DefectForm.vue")
    },
    {
      path: "reports",
      name: "DefectReport",
      component: () => import("@/views/defects/DefectReport.vue")
    }
  ]
}
```

### 7.3 侧边栏菜单

在 `frontend/src/layout/index.vue` 中增加 `currentModule === 'defects'` 分支：

- 缺陷看板：`/defects/dashboard`
- 缺陷列表：`/defects/list`
- 新建缺陷：`/defects/create`
- 缺陷报表：`/defects/reports`

并在计算 `currentModule` 的逻辑中识别 `/defects` 路径。

### 7.4 页面职责

| 页面 | 职责 |
| --- | --- |
| `DefectDashboard.vue` | 展示总缺陷数、待修复、待回归、已关闭、严重缺陷、逾期缺陷、趋势图 |
| `DefectList.vue` | 查询、筛选、分页、批量处理、导出 |
| `DefectForm.vue` | 新建/编辑缺陷，支持版本、模块、严重级别、优先级、指派人 |
| `DefectDetail.vue` | 缺陷详情、流转历史、评论、附件、状态操作 |
| `DefectReport.vue` | 缺陷汇总、版本分布、模块分布、人员处理统计、导出测试报告 |

### 7.5 前端 API 文件

新增 `frontend/src/api/defects.js`：

```js
import api from "@/utils/api"

export const getDefects = (params) => api.get("/defects/defects/", { params })
export const getDefect = (id) => api.get(`/defects/defects/${id}/`)
export const createDefect = (data) => api.post("/defects/defects/", data)
export const updateDefect = (id, data) => api.patch(`/defects/defects/${id}/`, data)
export const assignDefect = (id, data) => api.post(`/defects/defects/${id}/assign/`, data)
export const resolveDefect = (id, data) => api.post(`/defects/defects/${id}/resolve/`, data)
export const verifyDefect = (id, data) => api.post(`/defects/defects/${id}/verify/`, data)
export const rejectDefect = (id, data) => api.post(`/defects/defects/${id}/reject/`, data)
export const reopenDefect = (id, data) => api.post(`/defects/defects/${id}/reopen/`, data)
export const closeDefect = (id, data) => api.post(`/defects/defects/${id}/close/`, data)
export const bulkActionDefects = (data) => api.post("/defects/defects/bulk-action/", data)
export const getDefectSummary = (params) => api.get("/defects/defects/summary/", { params })
export const getDefectTrend = (params) => api.get("/defects/defects/trend/", { params })
```

导出接口如需下载文件，设置 `responseType: "blob"`。

## 8. 报表与导出设计

### 8.1 缺陷汇总报表

接口：`GET /api/defects/defects/summary/`

返回维度：

- 按状态统计。
- 按严重级别统计。
- 按优先级统计。
- 按版本统计。
- 按模块统计。
- 按处理人统计。
- 新增、关闭、遗留、重开数量。
- 缺陷关闭率、回归通过率、平均修复时长。

### 8.2 趋势报表

接口：`GET /api/defects/defects/trend/`

返回维度：

- 每日新增缺陷数。
- 每日关闭缺陷数。
- 每日遗留缺陷数。
- 每日重开缺陷数。

### 8.3 Excel 导出

接口：`GET /api/defects/defects/export/`

建议列：

- 缺陷编号
- 标题
- 项目
- 版本
- 模块
- 严重级别
- 优先级
- 状态
- 提交人
- 处理人
- 验证人
- 创建时间
- 解决时间
- 关闭时间
- 复现步骤

### 8.4 PDF 测试报告导出

接口：`GET /api/defects/defects/export-report/`

报告章节：

1. 报告概览。
2. 筛选条件。
3. 缺陷核心指标。
4. 缺陷状态分布。
5. 严重级别分布。
6. 版本/模块缺陷分布。
7. 人员处理统计。
8. 高风险缺陷明细。
9. 遗留缺陷清单。
10. 结论与风险提示。

## 9. 权限建议

结合当前项目角色，建议按项目成员角色控制：

| 角色 | 能力 |
| --- | --- |
| `owner` | 全量管理、删除、批量处理、导出 |
| `admin` | 全量管理、批量处理、导出 |
| `tester` | 提交、编辑自己提交的缺陷、回归验证、关闭、重新打开 |
| `developer` | 提交、接收指派、提交修复、驳回、评论 |
| `viewer` | 只读查看、导出可按团队策略决定 |

第一阶段可以先使用 `IsAuthenticated` 保证登录可访问；第二阶段再补充项目成员权限类。

## 10. 实施步骤

### 步骤 1：创建后端缺陷模块

```bash
python manage.py startapp defects apps/defects
```

然后补齐 `apps/defects/apps.py`，确保 `name = "apps.defects"`。

### 步骤 2：注册后端 app

在 `backend/settings.py` 的 `LOCAL_APPS` 增加：

```python
"apps.defects",
```

### 步骤 3：实现模型并生成迁移

编辑 `apps/defects/models.py`，增加：

- `Defect`
- `DefectTransition`
- `DefectComment`
- `DefectAttachment`

执行：

```bash
python manage.py makemigrations defects
python manage.py migrate
```

### 步骤 4：实现序列化器

在 `apps/defects/serializers.py` 增加：

- `DefectListSerializer`
- `DefectDetailSerializer`
- `DefectCreateSerializer`
- `DefectUpdateSerializer`
- `DefectTransitionSerializer`
- `DefectCommentSerializer`
- `DefectAttachmentSerializer`

重点：

- 列表接口返回轻量字段。
- 详情接口返回流转历史、评论、附件。
- 创建接口自动写入 `reporter`。
- 更新接口禁止前端直接改 `status`，状态变更走 action。

### 步骤 5：实现 ViewSet 与动作接口

在 `apps/defects/views.py` 增加 `DefectViewSet`：

- 继承 `ModelViewSet`。
- 配置 `permission_classes = [permissions.IsAuthenticated]`。
- 配置 `filterset_fields`、`search_fields`、`ordering_fields`。
- 使用 `@action` 实现 `assign`、`resolve`、`verify`、`reject`、`reopen`、`close`、`bulk_action`、`summary`、`trend`、`export`、`export_report`。

### 步骤 6：注册后端路由

新增 `apps/defects/urls.py`，并在 `backend/urls.py` 增加：

```python
path("api/defects/", include("apps.defects.urls")),
```

### 步骤 7：后端单元测试

在 `apps/defects/tests.py` 覆盖：

- 创建缺陷成功。
- 按版本、模块、状态、人员筛选。
- 指派状态流转。
- 修复后进入待回归。
- 回归通过后可关闭。
- 回归失败可重新打开。
- 驳回后可重新打开。
- 批量指派成功。
- 非法状态流转返回 400。
- Excel/PDF 导出返回正确响应头。

### 步骤 8：新增前端 API

新增 `frontend/src/api/defects.js`，封装缺陷管理接口。

### 步骤 9：新增前端页面

按职责新增：

- `frontend/src/views/defects/DefectDashboard.vue`
- `frontend/src/views/defects/DefectList.vue`
- `frontend/src/views/defects/DefectDetail.vue`
- `frontend/src/views/defects/DefectForm.vue`
- `frontend/src/views/defects/DefectReport.vue`

第一阶段页面最小可用能力：

- `DefectDashboard.vue`：展示汇总卡片和 ECharts 分布图。
- `DefectList.vue`：表格、筛选、分页、批量操作、导出。
- `DefectForm.vue`：新建/编辑表单。
- `DefectDetail.vue`：详情、状态操作、评论、流转历史。
- `DefectReport.vue`：汇总图表和导出按钮。

### 步骤 10：接入前端路由

在 `frontend/src/router/index.js` 增加 `/defects` 路由分支。

### 步骤 11：首页新增入口

在 `frontend/src/views/Home.vue`：

- 导入图标。
- 在卡片区域增加缺陷管理卡片。
- 在 `handleNavigate` 的 `routes` 中增加 `"defects": "/defects/dashboard"`。

### 步骤 12：侧边栏新增菜单

在 `frontend/src/layout/index.vue`：

- 增加 `currentModule === 'defects'` 菜单分支。
- 增加 `/defects` 的面包屑标题映射。

### 步骤 13：国际化补充

补充中文和英文菜单文案：

- `frontend/src/locales/lang/zh-cn/nav.js`
- `frontend/src/locales/lang/en/nav.js`

如页面文案较多，新增独立 `defect.js` 语言包。

## 11. 验证命令

### 11.1 后端验证

```bash
python manage.py makemigrations --check
python manage.py migrate --check
python manage.py test apps.defects
python manage.py runserver
```

浏览器访问：

- `http://127.0.0.1:8000/api/docs/`
- 确认 `/api/defects/defects/` 相关接口出现在 Swagger 文档中。

### 11.2 前端验证

```bash
cd frontend
npm run lint
npm run build
npm run dev
```

浏览器访问：

- `http://localhost:5173/home`
- 确认首页存在“Bug 缺陷管理”入口。
- 点击后进入 `/defects/dashboard`。
- 验证缺陷列表筛选、新建、详情流转、批量操作、报表导出。

## 12. 验收标准

### 12.1 功能验收

- 测试人员可以新建 Bug，并填写严重级别、优先级、所属版本、所属模块。
- 研发人员可以新建 Bug，也可以处理指派给自己的 Bug。
- Bug 可完成 `new -> assigned -> in_progress -> resolved -> verified -> closed` 主流程。
- Bug 可完成驳回、重新打开、回归失败重开等异常流程。
- 缺陷列表支持按版本、模块、状态、提交人、处理人、验证人、严重级别、优先级筛选。
- 支持批量指派、批量设置优先级、批量关闭。
- 缺陷看板能展示状态、严重级别、优先级、模块、版本分布。
- 支持导出 Excel 缺陷清单。
- 支持导出 PDF 测试报告。

### 12.2 技术验收

- `python manage.py test apps.defects` 通过。
- `npm run lint` 通过。
- `npm run build` 通过。
- Swagger 能查看缺陷管理接口。
- 新增代码没有修改无关模块行为。
- 新增迁移可在空库和已有库执行。

## 13. 交付建议

建议分 3 个迭代交付：

### 第一迭代：缺陷基础闭环

- 后端缺陷模型、CRUD、列表筛选。
- 首页入口。
- 缺陷列表、新建、详情。
- 指派、修复、回归、关闭基础流转。

### 第二迭代：批量处理与报表

- 批量指派、批量优先级、批量关闭。
- 缺陷看板。
- 汇总统计、趋势统计。
- Excel 导出。

### 第三迭代：测试报告与权限增强

- PDF 测试报告导出。
- 项目成员权限控制。
- 附件、评论、操作审计增强。
- 与测试用例、测试执行记录联动。

## 14. 风险与注意事项

- 当前 `Version` 与 `Project` 是多对多关系，创建或更新缺陷时必须校验版本是否属于所选项目，否则会出现跨项目版本数据。
- 第一阶段如使用文本字段 `module`，模块名称可能不统一；后续建议抽象 `ProjectModule` 表。
- 批量关闭需要严格限制来源状态，避免未验证缺陷被直接关闭。
- PDF 报告中如包含中文，需要确认字体配置，否则可能出现乱码。
- 缺陷附件上传需要限制文件大小和文件类型，避免存储膨胀和安全风险。
- 若未来要与 API/UI/APP 自动化失败结果自动生成 Bug，需要为 `source` 和外部执行记录预留关联字段。

## 15. 当前已落地状态（2026-06-12）

### 15.1 已完成范围

- 已创建并注册后端缺陷模块 `apps.defects`。
- 已实现缺陷数据模型：`Defect`、`DefectTransition`、`DefectComment`、`DefectAttachment`。
- 已实现缺陷接口：CRUD、指派、开始修复、提交修复、回归通过、驳回、重新打开、关闭、批量处理、汇总、趋势、Excel 导出、PDF 报告导出。
- 已实现项目访问范围过滤，缺陷只返回当前用户可访问项目下的数据。
- 已实现版本归属项目校验，避免跨项目版本被写入缺陷。
- 已实现项目角色级权限控制，`viewer` 仅可读；创建、流转、评论、附件上传按项目角色控制。
- 已接入前端模块入口：首页卡片、侧边栏菜单、路由、国际化菜单文案。
- 已新增前端缺陷页面：缺陷看板、缺陷列表、新建/编辑、详情流转、缺陷报表。
- 已新增详情页评论发布与附件上传交互。
- 已收紧关闭状态流转，仅允许符合状态机规则的缺陷进入 `closed`。
- 已支持 PDF 中文字体注册与中文报告导出。
- 已增加附件安全校验，限制附件类型与 10MB 大小上限。
- 已将缺陷看板与缺陷报表升级为 ECharts 图表展示，风格与现有项目报表页保持一致。
- 已执行开发库迁移校验，当前数据库状态为 `No migrations to apply`。
- 已对齐前后端接口字段：
  - 创建/编辑使用 `project_id`、`version_id`、`assignee_id`。
  - 指派使用 `assignee_id`。
  - 批量处理使用 `defect_ids`。
  - 批量优先级动作使用 `set_priority`。
  - 批量版本动作使用 `set_version`。
  - 看板/报表读取 `status_distribution`、`severity_distribution`、`priority_distribution`、`severe`。

### 15.2 已执行验证

```bash
venv\Scripts\python.exe manage.py check
venv\Scripts\python.exe manage.py test apps.defects
cd frontend
npm.cmd run build
```

验证结果：

- Django 系统检查通过。
- 缺陷模块 API 测试通过，当前覆盖 10 条用例。
- 前端生产构建通过。
- 前端构建存在项目原有 Vite 警告，包括 `web-tree-sitter` 的 `fs/path` externalized、`eval` 警告、动态/静态混合导入和 chunk 体积警告；本次缺陷模块没有引入构建失败。

### 15.3 当前仍需后续增强

- 当前 PDF 已支持中文字体注册；若部署环境没有可用中文字体，需要在服务器镜像中补齐字体资源。
- 当前附件安全校验基于扩展名、Content-Type 和大小限制，后续如需更高安全等级，可再增加病毒扫描或内容签名校验。
- 当前与测试用例、测试执行记录的联动仍未实现。
