import {
  ATTENDANCE_FUTURE_WARNING_MESSAGE,
  ATTENDANCE_FUTURE_WARNING_TITLE,
  isAttendanceDateTooFarAhead,
} from './attendanceDateGuard';

let showHandler = null;

export function registerAttendanceFutureWarningHandler(handler) {
  showHandler = typeof handler === 'function' ? handler : null;
  return () => {
    if (showHandler === handler) showHandler = null;
  };
}

/**
 * If dayKey is too far in the future, show the branded warning and return true (blocked).
 * Unmarking / clearing should skip this helper.
 */
export function warnIfAttendanceDateTooFarAhead(dayKey) {
  if (!isAttendanceDateTooFarAhead(dayKey)) return false;
  if (typeof showHandler === 'function') {
    showHandler({
      title: ATTENDANCE_FUTURE_WARNING_TITLE,
      message: ATTENDANCE_FUTURE_WARNING_MESSAGE,
    });
    return true;
  }
  if (typeof window !== 'undefined' && typeof window.alert === 'function') {
    window.alert(`${ATTENDANCE_FUTURE_WARNING_TITLE}\n\n${ATTENDANCE_FUTURE_WARNING_MESSAGE}`);
  }
  return true;
}
