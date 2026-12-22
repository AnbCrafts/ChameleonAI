import { asyncHandler } from '../utils/asyncHandler.utils.js';
import { sendCreated, sendPaginated, sendSuccess } from '../utils/apiResponse.utils.js';
import * as salesService from '../services/superAdminSales.service.js';

export const getSalesSummary = asyncHandler(async (_request, reply) => {
  const data = await salesService.getSalesSummary();
  return sendSuccess(reply, { data });
});

export const listSubscriptions = asyncHandler(async (request, reply) => {
  const { items, nextCursor, hasMore } = await salesService.listSubscriptions(request.query);
  return sendPaginated(reply, { data: items, nextCursor, hasMore });
});

export const listPlans = asyncHandler(async (_request, reply) => {
  const data = await salesService.listPlans();
  return sendSuccess(reply, { data });
});

export const createPlan = asyncHandler(async (request, reply) => {
  const data = await salesService.createPlan(request.body);
  return sendCreated(reply, { message: 'Plan created', data });
});

export const updatePlan = asyncHandler(async (request, reply) => {
  const data = await salesService.updatePlan(request.params.planId, request.body);
  return sendSuccess(reply, { message: 'Plan updated', data });
});
