import React, { useEffect, useState, useCallback } from 'react';
import ConfirmDialog from '../ConfirmDialog';
import {
  ATTENDANCE_FUTURE_WARNING_MESSAGE,
  ATTENDANCE_FUTURE_WARNING_TITLE,
} from '../../lib/attendanceDateGuard';
import { registerAttendanceFutureWarningHandler } from '../../lib/attendanceFutureWarning';

/**
 * Global Learnadoodle warning modal for future attendance marks.
 * Mount once near the app shell so any mark path can call warnIfAttendanceDateTooFarAhead().
 */
export default function AttendanceFutureWarningHost() {
  const [visible, setVisible] = useState(false);
  const [title, setTitle] = useState(ATTENDANCE_FUTURE_WARNING_TITLE);
  const [message, setMessage] = useState(ATTENDANCE_FUTURE_WARNING_MESSAGE);

  const close = useCallback(() => setVisible(false), []);

  useEffect(() => {
    return registerAttendanceFutureWarningHandler(({ title: nextTitle, message: nextMessage } = {}) => {
      setTitle(nextTitle || ATTENDANCE_FUTURE_WARNING_TITLE);
      setMessage(nextMessage || ATTENDANCE_FUTURE_WARNING_MESSAGE);
      setVisible(true);
    });
  }, []);

  return (
    <ConfirmDialog
      visible={visible}
      title={title}
      message={message}
      confirmLabel="Got it"
      hideCancel
      brandConfirm
      centerActions
      onConfirm={close}
      onCancel={close}
    />
  );
}
