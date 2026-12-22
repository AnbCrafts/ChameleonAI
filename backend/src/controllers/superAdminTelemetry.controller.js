import { asyncHandler } from '../utils/asyncHandler.utils.js';
import { sendSuccess } from '../utils/apiResponse.utils.js';
import * as telemetryService from '../services/superAdminTelemetry.service.js';

export const getOverview = asyncHandler(async (_request, reply) => {
  const data = await telemetryService.getPlatformOverview();
  return sendSuccess(reply, { data });
});

export const getDbTelemetry = asyncHandler(async (_request, reply) => {
  const data = await telemetryService.getDbTelemetry();
  return sendSuccess(reply, { data });
});

export const listDlqMessages = asyncHandler(async (_request, reply) => {
  const data = await telemetryService.listDlqMessages();
  return sendSuccess(reply, { data });
});

export const replayDlqMessage = asyncHandler(async (request, reply) => {
  const data = await telemetryService.replayDlqMessage(request.params.msgId);
  return sendSuccess(reply, { message: 'Message re-queued for delivery', data });
});

export const discardDlqMessage = asyncHandler(async (request, reply) => {
  await telemetryService.discardDlqMessage(request.params.msgId);
  return sendSuccess(reply, { message: 'DLQ message discarded' });
});
