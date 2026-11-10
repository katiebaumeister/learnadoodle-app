import { Platform } from 'react-native';
import {
  createBulletinPost,
  dedupeFamilySystemBulletinPosts,
  familySystemBulletinPostExists,
} from './services/bulletinClient';
import { invalidateBulletinPostsCache } from './bulletinBoardCache';

export const HOME_GETTING_STARTED_SYSTEM_KIND = 'home_getting_started';

export const HOME_WELCOME_LABEL = 'Welcome to Learnadoodle';

export const HOME_WELCOME_INTRO = "Welcome to your family's learning home.";

/** Soft chip colors for the welcome bulletin only (not the tab bar). */
export const HOME_GETTING_STARTED_ICON_STYLES = {
  home: { iconTint: '#3B82F6', iconBg: 'rgba(59, 130, 246, 0.16)' },
  messages: { iconTint: '#0EA5A4', iconBg: 'rgba(14, 165, 164, 0.16)' },
  planner: { iconTint: '#F59E0B', iconBg: 'rgba(245, 158, 11, 0.16)' },
  subjects: { iconTint: '#16A34A', iconBg: 'rgba(22, 163, 74, 0.16)' },
  materials: { iconTint: '#EA580C', iconBg: 'rgba(234, 88, 12, 0.16)' },
  'school-year': { iconTint: '#64748B', iconBg: 'rgba(100, 116, 139, 0.16)' },
};

/** Same Getting Started rows as the phone app welcome bulletin. */
export const HOME_GETTING_STARTED_ITEMS = [
  {
    key: 'home',
    title: 'Catch up on Home',
    description: 'See your week at a glance, family updates, and what’s coming next.',
    ...HOME_GETTING_STARTED_ICON_STYLES.home,
  },
  {
    key: 'messages',
    title: 'Stay in touch in Messages',
    description: 'Send notes, questions, and updates to your family.',
    ...HOME_GETTING_STARTED_ICON_STYLES.messages,
  },
  {
    key: 'planner',
    title: 'Schedule lessons in Planner',
    description: 'Plan classes, events, days off, and daily learning on your calendar.',
    ...HOME_GETTING_STARTED_ICON_STYLES.planner,
  },
  {
    key: 'subjects',
    title: 'Organize classwork in Subjects',
    description: 'Upload lesson plans, and share announcements so everyone knows what’s next.',
    ...HOME_GETTING_STARTED_ICON_STYLES.subjects,
  },
  {
    key: 'materials',
    title: 'Organize resources in Materials',
    description: 'Store files, links, and lesson materials in one place, and attach them to events.',
    ...HOME_GETTING_STARTED_ICON_STYLES.materials,
  },
  {
    key: 'school-year',
    title: 'Customize your school year',
    description: 'Keep family details and defaults up to date—children, preferences, and how your household learns.',
    ...HOME_GETTING_STARTED_ICON_STYLES['school-year'],
  },
];

export const HOME_WELCOME_BULLETIN_BODY = `${HOME_WELCOME_INTRO}

Getting Started
${HOME_GETTING_STARTED_ITEMS.map((item) => `• ${item.title} — ${item.description}`).join('\n')}

💡 Tip
You can dismiss this message at any time.`;

/** Always show the current home welcome copy, including for posts seeded with older text. */
export function normalizeHomeGettingStartedBulletinBody(_body) {
  return HOME_WELCOME_BULLETIN_BODY;
}

export function buildHomeWelcomeBulletinBody(_planningMode) {
  return HOME_WELCOME_BULLETIN_BODY;
}

/** In-flight seeds per family — prevents onboarding + home mount races from double-inserting. */
const seedInFlightByFamily = new Map();

function isUniqueViolation(error) {
  const code = String(error?.code || error?.error?.code || '');
  const msg = String(error?.message || error?.error?.message || error || '').toLowerCase();
  return code === '23505' || msg.includes('duplicate') || msg.includes('unique');
}

function notifyBulletinRefresh(familyId) {
  invalidateBulletinPostsCache(familyId);
  if (Platform.OS === 'web' && typeof window !== 'undefined') {
    window.dispatchEvent(
      new CustomEvent('refreshBulletinBoard', {
        detail: { familyId },
      }),
    );
  }
}

export async function seedHomeWelcomeBulletinPost({ familyId, planningMode }) {
  if (!familyId) {
    return { data: null, error: new Error('Missing family id') };
  }

  const existing = seedInFlightByFamily.get(familyId);
  if (existing) return existing;

  let settle;
  const gate = new Promise((resolve) => {
    settle = resolve;
  });
  // Register synchronously before any await so concurrent callers share this gate.
  seedInFlightByFamily.set(familyId, gate);

  (async () => {
    try {
      // Clean up duplicates from earlier races (keep oldest).
      const dedupe = await dedupeFamilySystemBulletinPosts(
        familyId,
        HOME_GETTING_STARTED_SYSTEM_KIND,
      );
      if (dedupe.removed > 0) {
        notifyBulletinRefresh(familyId);
      }

      const alreadySeeded = await familySystemBulletinPostExists(
        familyId,
        HOME_GETTING_STARTED_SYSTEM_KIND,
      );
      if (alreadySeeded) {
        settle({ data: null, error: null, skipped: true });
        return;
      }

      const result = await createBulletinPost({
        familyId,
        subjectId: null,
        body: buildHomeWelcomeBulletinBody(planningMode),
        visibility: 'all',
        source: 'learnadoodle',
        systemKind: HOME_GETTING_STARTED_SYSTEM_KIND,
      });

      if (result.error) {
        if (isUniqueViolation(result.error)) {
          await dedupeFamilySystemBulletinPosts(familyId, HOME_GETTING_STARTED_SYSTEM_KIND);
          settle({ data: null, error: null, skipped: true });
          return;
        }
        settle({ data: null, error: result.error, skipped: false });
        return;
      }

      if (result.data) {
        notifyBulletinRefresh(familyId);
      }
      settle(result);
    } catch (err) {
      settle({ data: null, error: err, skipped: false });
    } finally {
      seedInFlightByFamily.delete(familyId);
    }
  })();

  return gate;
}
