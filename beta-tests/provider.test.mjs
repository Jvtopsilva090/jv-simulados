import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createQuestProvider } from '../supabase/functions/beta-exam/quest-provider.mjs';
test('commercial Quest integration is disabled without any credentials',async()=>{
  await assert.rejects(createQuestProvider().fetchQuestions(),/commercial_license_not_configured/);
});
