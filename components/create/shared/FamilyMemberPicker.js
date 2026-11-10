import React from 'react';
import { View, Text, TouchableOpacity, Platform } from 'react-native';
import { createModalStyles as styles } from './createModalStyles';
import { labelAssigneeName } from '../../../lib/eventAssigneeOptions';
import { useAuth } from '../../../contexts/AuthContext';
import { useSession } from '../../../contexts/SessionContext';

function ChipRow({ children, style }) {
  return <View style={[styles.chipRow, style]}>{children}</View>;
}

export default function FamilyMemberPicker({
  familyMembers = [],
  selectedIds = [],
  onChange,
  error = null,
  label = 'Choose one or more family members',
  required = true,
}) {
  const members = Array.isArray(familyMembers) ? familyMembers : [];
  const { user } = useAuth();
  const session = useSession();
  const currentUserId = user?.id || null;
  const currentChildId = session?.child_id || null;

  return (
    <View style={styles.formGroup}>
      <Text style={styles.fieldLabel}>
        {label}
        {required ? <Text style={styles.required}> *</Text> : null}
      </Text>
      <ChipRow>
        {members.map((m) => {
          const isSelected = selectedIds.some((id) => String(id) === String(m.id));
          const displayName = labelAssigneeName(m, { currentUserId, currentChildId });
          return (
            <TouchableOpacity
              key={String(m.id)}
              onPress={() => {
                if (isSelected) {
                  onChange(selectedIds.filter((id) => String(id) !== String(m.id)));
                } else {
                  onChange([...selectedIds, m.id]);
                }
              }}
              style={[
                styles.dropdownOption,
                styles.assigneePill,
                isSelected && styles.dropdownOptionActive,
              ]}
              {...(Platform.OS === 'web' && { cursor: 'pointer' })}
            >
              <Text
                style={[
                  styles.dropdownOptionText,
                  styles.assigneePillText,
                  isSelected && [styles.assigneePillTextActive, styles.dropdownOptionTextActive],
                ]}
              >
                {displayName}
              </Text>
            </TouchableOpacity>
          );
        })}
      </ChipRow>
      {error ? <Text style={styles.errorTextSmall}>{error}</Text> : null}
    </View>
  );
}

export function resolveDefaultAssigneeIds({ defaultChildIds, defaultChildId, familyMembers }) {
  if (Array.isArray(defaultChildIds) && defaultChildIds.length > 0) return defaultChildIds;
  if (defaultChildId) return [defaultChildId];
  const childOnly = (Array.isArray(familyMembers) ? familyMembers : [])
    .filter((m) => {
      const role = String(m?.member_role || m?.role || 'child')
        .trim()
        .toLowerCase();
      return role === 'child' || role === 'student';
    })
    .map((m) => m?.id)
    .filter(Boolean);
  // Only auto-select when there is exactly one child; otherwise leave unselected.
  return childOnly.length === 1 ? childOnly : [];
}
