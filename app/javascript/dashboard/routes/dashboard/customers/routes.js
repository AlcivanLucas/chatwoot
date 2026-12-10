import { frontendURL } from '../../../helper/URLHelper';
import CustomersIndex from './pages/CustomersIndex.vue';
import CustomerShow from './pages/CustomerShow.vue';

// Mesmas permissões das rotas de contatos.
const meta = { permissions: ['administrator', 'agent', 'contact_manage'] };

export const routes = [
  {
    path: frontendURL('accounts/:accountId/customers'),
    name: 'customers_index',
    component: CustomersIndex,
    meta,
  },
  {
    path: frontendURL('accounts/:accountId/customers/:customerId'),
    name: 'customers_show',
    component: CustomerShow,
    meta,
  },
];
