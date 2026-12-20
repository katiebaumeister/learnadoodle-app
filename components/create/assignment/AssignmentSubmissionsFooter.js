import React from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Platform } from 'react-native';
import { Check, Pencil, RotateCcw, Save, X } from 'lucide-react';
import { modalButtonStyles, MODAL_ACCENT_TEXT } from '../../ui/modalButtonStyles';

export default function AssignmentSubmissionsFooter({
  onCancel,
  onReturnForChanges,
  onEditAssignment,
  onMarkComplete,
  onSaveSubmission,
  submitting = false,
  showReturnForChanges = false,
  /** no_response | attachment | structured_qa */
  responseType = 'no_response',
}) {
  const isNoResponse = responseType === 'no_response' || responseType === 'none';
  const primaryLabel = isNoResponse ? 'Mark complete' : 'Save review';
  const primaryAction = isNoResponse ? onMarkComplete : onSaveSubmission;
  const primaryA11y = isNoResponse ? 'Mark complete' : 'Save review';

  return (
    <View style={styles.row}>
      <TouchableOpacity
        onPress={onCancel}
        disabled={submitting}
        style={[styles.cancelButton, submitting && styles.buttonDisabled]}
        activeOpacity={0.9}
        accessibilityRole="button"
        accessibilityLabel="Cancel"
        {...(Platform.OS === 'web' && { cursor: submitting ? 'not-allowed' : 'pointer' })}
      >
        <X size={16} color="#374151" />
        <Text style={styles.cancelButtonText}>Cancel</Text>
      </TouchableOpacity>

      <View style={styles.actionGroup}>
        {showReturnForChanges ? (
          <TouchableOpacity
            onPress={onReturnForChanges}
            disabled={submitting}
            style={[styles.actionButton, styles.sendBackButton, submitting && styles.buttonDisabled]}
            activeOpacity={0.9}
            accessibilityRole="button"
            accessibilityLabel="Return for changes"
            {...(Platform.OS === 'web' && { cursor: submitting ? 'not-allowed' : 'pointer' })}
          >
            <RotateCcw size={16} color="#B45309" />
            <Text style={styles.sendBackText}>Return for changes</Text>
          </TouchableOpacity>
        ) : null}

        {onEditAssignment ? (
          <TouchableOpacity
            onPress={onEditAssignment}
            disabled={submitting}
            style={[
              styles.actionButton,
              modalButtonStyles.secondaryButton,
              submitting && modalButtonStyles.buttonDisabled,
            ]}
            activeOpacity={0.9}
            accessibilityRole="button"
            accessibilityLabel="Edit assignment"
            {...(Platform.OS === 'web' && { cursor: submitting ? 'not-allowed' : 'pointer' })}
          >
            <Pencil size={16} color={MODAL_ACCENT_TEXT} />
            <Text style={modalButtonStyles.secondaryButtonText}>Edit assignment</Text>
          </TouchableOpacity>
        ) : null}

        {!isNoResponse ? (
          <TouchableOpacity
            onPress={onMarkComplete}
            disabled={submitting}
            style={[
              styles.actionButton,
              modalButtonStyles.secondaryButton,
              submitting && modalButtonStyles.buttonDisabled,
            ]}
            activeOpacity={0.9}
            accessibilityRole="button"
            accessibilityLabel="Mark complete"
            {...(Platform.OS === 'web' && { cursor: submitting ? 'not-allowed' : 'pointer' })}
          >
            <Check size={16} color={MODAL_ACCENT_TEXT} />
            <Text style={modalButtonStyles.secondaryButtonText}>Mark complete</Text>
          </TouchableOpacity>
        ) : null}

        <TouchableOpacity
          onPress={primaryAction}
          disabled={submitting}
          style={[
            styles.actionButton,
            modalButtonStyles.primaryButton,
            submitting && modalButtonStyles.buttonDisabled,
          ]}
          activeOpacity={0.9}
          accessibilityRole="button"
          accessibilityLabel={primaryA11y}
          {...(Platform.OS === 'web' && { cursor: submitting ? 'not-allowed' : 'pointer' })}
        >
          {isNoResponse ? <Check size={16} color="#FFFFFF" /> : <Save size={16} color="#FFFFFF" />}
          <Text style={modalButtonStyles.primaryButtonText}>{primaryLabel}</Text>
        </TouchableOpacity>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    width: '100%',
    minHeight: 64,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: 12,
  },
  actionGroup: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 10,
    flexShrink: 1,
    flexWrap: 'wrap',
    justifyContent: 'flex-end',
  },
  cancelButton: {
    minHeight: 50,
    paddingVertical: 12,
    paddingHorizontal: 18,
    borderRadius: 16,
    backgroundColor: '#E5E7EB',
    borderWidth: 1,
    borderColor: '#E5E7EB',
    alignItems: 'center',
    justifyContent: 'center',
    flexDirection: 'row',
    gap: 8,
    flexShrink: 0,
    ...(Platform.OS === 'web' && { cursor: 'pointer' }),
  },
  cancelButtonText: {
    fontSize: 16,
    fontWeight: '700',
    color: '#374151',
    ...(Platform.OS === 'web' && {
      fontFamily: '"League Spartan", sans-serif',
    }),
  },
  actionButton: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'center',
    gap: 8,
    minHeight: 50,
    paddingHorizontal: 18,
    paddingVertical: 12,
    borderRadius: 16,
    borderWidth: 1,
    ...(Platform.OS === 'web' && { cursor: 'pointer' }),
  },
  sendBackButton: {
    borderColor: '#FDE68A',
    backgroundColor: '#FFFBEB',
  },
  sendBackText: {
    fontSize: 16,
    fontWeight: '700',
    color: '#B45309',
    ...(Platform.OS === 'web' && {
      fontFamily: '"League Spartan", sans-serif',
    }),
  },
  buttonDisabled: {
    opacity: 0.65,
    ...(Platform.OS === 'web' && { cursor: 'not-allowed' }),
  },
});
