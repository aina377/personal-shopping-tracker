// One-off cleanup (2026-11-25): removes the fields the app no longer writes or
// reads. Uses the Firebase CLI login (`firebase login`), so no service account
// key is needed.
//
//   node remove_unused_fields.mjs           list what would be removed (default)
//   node remove_unused_fields.mjs --apply   remove those fields
//
// Only the listed fields are deleted. No document is deleted and no other field
// is touched: each write sends an update mask of just those fields, and only
// when the document still exists.

import { createRequire } from 'node:module';
import { execSync } from 'node:child_process';
import path from 'node:path';

const PROJECT = 'personal-shopping-tracke-9b3a0';
const ROOT = `projects/${PROJECT}/databases/(default)/documents`;
const BASE = 'https://firestore.googleapis.com/v1';
const apply = process.argv.includes('--apply');

/** Collection path pattern -> fields that are no longer used. */
const UNUSED = {
  users: ['profileImageUrl'],
  expenses: ['receiptImageUrl'],
  'users/*/settings': ['activePeriod'],
  shoppingLists: ['totalAmount', 'remainingBudget', 'budgetStatus', 'updatedAt'],
  'shoppingLists/*/items': ['imageUrl', 'listId'],
};

const globalModules = execSync('npm root -g', { encoding: 'utf8' }).trim();
const require = createRequire(path.join(globalModules, 'firebase-tools', 'lib', 'x.js'));
const auth = require('./auth.js');
const account = auth.getGlobalDefaultAccount();
if (!account) {
  console.error('Not logged in. Run `firebase login` first.');
  process.exit(2);
}
const { access_token: token } = await auth.getAccessToken(
  account.tokens.refresh_token,
  ['https://www.googleapis.com/auth/cloud-platform'],
);

async function call(url, method = 'GET', body) {
  const response = await fetch(url, {
    method,
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!response.ok) {
    throw new Error(`${response.status} ${method} ${url}: ${await response.text()}`);
  }
  return response.json();
}

async function listDocuments(collectionPath) {
  const documents = [];
  let pageToken = '';
  do {
    const query = `pageSize=300${pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : ''}`;
    const page = await call(`${BASE}/${ROOT}/${collectionPath}?${query}`);
    documents.push(...(page.documents ?? []));
    pageToken = page.nextPageToken ?? '';
  } while (pageToken);
  return documents;
}

const relative = (name) => name.slice(ROOT.length + 1);

// Expands "users/*/settings" into the real collection paths.
async function collectionPaths(pattern) {
  const [first, ...rest] = pattern.split('/*/');
  let paths = [first];
  for (const sub of rest) {
    const next = [];
    for (const parent of paths) {
      for (const document of await listDocuments(parent)) {
        next.push(`${relative(document.name)}/${sub}`);
      }
    }
    paths = next;
  }
  return paths;
}

let total = 0;
for (const [pattern, fields] of Object.entries(UNUSED)) {
  for (const collectionPath of await collectionPaths(pattern)) {
    for (const document of await listDocuments(collectionPath)) {
      const present = fields.filter((field) => field in (document.fields ?? {}));
      if (present.length === 0) continue;
      total += present.length;
      console.log(`${apply ? 'removing' : 'would remove'} ${relative(document.name)}: ${present.join(', ')}`);
      if (!apply) continue;
      const mask = present
        .map((field) => `updateMask.fieldPaths=${encodeURIComponent(field)}`)
        .join('&');
      // Fields named in the mask but absent from the body are deleted.
      await call(`${BASE}/${document.name}?${mask}&currentDocument.exists=true`, 'PATCH', {
        fields: {},
      });
    }
  }
}

if (total === 0) console.log('Nothing to remove. The database only has fields the app uses.');
else if (!apply) console.log(`\n${total} fields. Nothing was changed. Run again with --apply to remove them.`);
else console.log(`\nRemoved ${total} fields. Run again without --apply to confirm nothing is left.`);
