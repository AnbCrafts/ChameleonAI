import { z } from 'zod';
import { commonFields } from './common.validation.js';

export const knowledgeFileFields = {
  id: commonFields.uuid,
  file_name: z.string().trim().min(1).max(255),
  source_type: z.enum(['pdf', 'docx', 'md', 'txt', 'url', 'faq']),
  mime_type: z.string().trim().min(3).max(120),
  file_size_bytes: z.number().int().positive().max(50 * 1024 * 1024), // 50 MB cap
  sha256_checksum: z.string().regex(/^[a-fA-F0-9]{64}$/, 'Must be a valid 64-char SHA-256 hex digest'),
  visibility_scope: z.enum(['public', 'internal_only']).default('public'),
  url: z.string().url('Must be a valid HTTP/HTTPS URL'),
};

export const presignUploadSchema = z.object({
  file_name: knowledgeFileFields.file_name,
  source_type: z.enum(['pdf', 'docx', 'md', 'txt']),
  mime_type: knowledgeFileFields.mime_type,
  file_size_bytes: knowledgeFileFields.file_size_bytes,
  sha256_checksum: knowledgeFileFields.sha256_checksum,
  visibility_scope: knowledgeFileFields.visibility_scope,
});

export const crawlUrlSchema = z.object({
  url: knowledgeFileFields.url,
  visibility_scope: knowledgeFileFields.visibility_scope,
});
