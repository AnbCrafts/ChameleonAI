import { healthCheck, botPing, getJwksEndpoint } from '../controllers/system.controller.js';

export async function systemRoutes(app) {
  app.get('/health', healthCheck);
  app.get('/v1/bots/:slug/ping', botPing);
  app.get('/.well-known/jwks.json', getJwksEndpoint);
}
