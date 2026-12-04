import { frontendURL } from '../../../helper/URLHelper';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions';
import KanbanOverview from './pages/KanbanOverview.vue';
import KanbanBoard from './pages/KanbanBoard.vue';
import SdrDashboard from './pages/SdrDashboard.vue';

const meta = { permissions: [...ROLES, ...CONVERSATION_PERMISSIONS] };

export const routes = [
  {
    path: frontendURL('accounts/:accountId/kanban'),
    name: 'kanban_overview',
    component: KanbanOverview,
    meta,
  },
  {
    path: frontendURL('accounts/:accountId/sdr'),
    name: 'kanban_sdr',
    component: SdrDashboard,
    meta,
  },
  {
    path: frontendURL('accounts/:accountId/kanban/:pipelineId'),
    name: 'kanban_pipeline',
    component: KanbanBoard,
    meta,
  },
];
