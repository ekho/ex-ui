import { createOpenAPI } from 'fumadocs-openapi/server';

// Keep this copy in sync with frontend/public/openapi.json in this repository.
export const openapi = createOpenAPI({
  input: ['./public/openapi.json'],
});
