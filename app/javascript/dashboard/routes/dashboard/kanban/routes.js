import { frontendURL } from '../../../helper/URLHelper';
import { ROLES, CONVERSATION_PERMISSIONS } from 'dashboard/constants/permissions';
import KanbanIndex from './KanbanIndex.vue';

export const routes = [
  {
    path: frontendURL('accounts/:accountId/kanban'),
    name: 'kanban_index',
    component: KanbanIndex,
    meta: { permissions: [...ROLES, ...CONVERSATION_PERMISSIONS] },
  },
];
