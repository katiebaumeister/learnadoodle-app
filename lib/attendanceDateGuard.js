export const ATTENDANCE_FUTURE_WARNING_TITLE = 'A little early!';
export const ATTENDANCE_FUTURE_WARNING_MESSAGE =
  "That day's still ahead on the calendar. You can mark attendance for today — and we leave one extra day of wiggle room for time zones — but future days stay closed until they arrive.";

export function localAttendanceYmd(date = new Date()) {
  const year = date.getFullYear();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${year}-${month}-${day}`;
}

export function addDaysToYmd(ymd, days) {
  const match = String(ymd || '')
    .trim()
    .match(/^(\d{4})-(\d{2})-(\d{2})$/);
  if (!match) return '';
  const date = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
  if (Number.isNaN(date.getTime())) return '';
  date.setDate(date.getDate() + days);
  return localAttendanceYmd(date);
}

export function latestAttendanceMarkableYmd(now = new Date()) {
  return addDaysToYmd(localAttendanceYmd(now), 1);
}

export function normalizeAttendanceDayKey(value) {
  const raw = String(value || '').trim();
  if (!raw) return '';
  if (/^\d{4}-\d{2}-\d{2}$/.test(raw)) return raw;
  const date = new Date(raw);
  if (Number.isNaN(date.getTime())) return raw.slice(0, 10);
  return localAttendanceYmd(date);
}

export function isAttendanceDateTooFarAhead(dayKey, now = new Date()) {
  const key = normalizeAttendanceDayKey(dayKey);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(key)) return false;
  return key > latestAttendanceMarkableYmd(now);
}
