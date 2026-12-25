// Made-up secrets for the local emulator only. Git ignores the file.
import { writeFileSync } from 'node:fs';

writeFileSync(new URL('../.secret.local', import.meta.url), [
  'CODE_SECRET=local-test', 'CODES_MAIL_PASSWORD=local-test',
  'REVIEWER_EMAIL=reviewer@example.com', 'REVIEWER_CODE=246810', '',
].join('\n'));
