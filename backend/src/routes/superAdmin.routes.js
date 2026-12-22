import { z } from 'zod';
import {
  getOverview,
  getDbTelemetry,
  listDlqMessages,
  replayDlqMessage,
  discardDlqMessage,
} from '../controllers/superAdminTelemetry.controller.js';
import {
  getSalesSummary,
  listSubscriptions,
  listPlans,
  createPlan,
  updatePlan,
} from '../controllers/superAdminSales.controller.js';
import { authenticate } from '../middlewares/authenticate.middleware.js';
import { requireSuperAdmin } from '../middlewares/authorize.middleware.js';
import { validate } from '../middlewares/validate.middleware.js';
import { commonFields, cursorPaginationSchema } from '../validations/common.validation.js';
import { createPlanSchema, updatePlanSchema } from '../validations/plans.validation.js';

const msgIdParams = z.object({ msgId: commonFields.uuid });
const planIdParams = z.object({ planId: commonFields.uuid });

export async function superAdminRoutes(app) {
  app.addHook('preHandler', authenticate);
  app.addHook('preHandler', requireSuperAdmin);

  // Overview & Telemetry
  app.get('/v1/super-admin/overview', getOverview);
  app.get('/v1/super-admin/telemetry/db', getDbTelemetry);
  app.get('/v1/super-admin/telemetry/dlq', listDlqMessages);
  app.post(
    '/v1/super-admin/telemetry/dlq/:msgId/replay',
    { preHandler: [validate({ params: msgIdParams })] },
    replayDlqMessage
  );
  app.delete(
    '/v1/super-admin/telemetry/dlq/:msgId',
    { preHandler: [validate({ params: msgIdParams })] },
    discardDlqMessage
  );

  // Sales, Subscriptions & Plans Catalog
  app.get('/v1/super-admin/sales/summary', getSalesSummary);
  app.get(
    '/v1/super-admin/sales/subscriptions',
    { preHandler: [validate({ query: cursorPaginationSchema })] },
    listSubscriptions
  );
  app.get('/v1/super-admin/plans', listPlans);
  app.post(
    '/v1/super-admin/plans',
    { preHandler: [validate({ body: createPlanSchema })] },
    createPlan
  );
  app.patch(
    '/v1/super-admin/plans/:planId',
    { preHandler: [validate({ params: planIdParams, body: updatePlanSchema })] },
    updatePlan
  );
}
