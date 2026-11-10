import React from 'react';
import { Platform, Pressable, StyleSheet, View } from 'react-native';
import { MAIN_NAV_ICONS } from './mainNavIcons';

const TABS = [
  { key: 'home', label: 'Home', icon: MAIN_NAV_ICONS.home },
  { key: 'messages', label: 'Messages', icon: MAIN_NAV_ICONS.messages },
  { key: 'planner', label: 'Planner', icon: MAIN_NAV_ICONS.planner },
  { key: 'create', label: 'Create', icon: MAIN_NAV_ICONS.create, plus: true },
  { key: 'learning', label: 'Learning', icon: MAIN_NAV_ICONS.learning },
  { key: 'materials', label: 'Materials', icon: MAIN_NAV_ICONS.materials },
  { key: 'profile', label: 'Settings', icon: MAIN_NAV_ICONS.profile },
];

function tabIsActive(key, topActive) {
  if (key === 'learning') return topActive === 'learning' || topActive === 'subjects';
  if (key === 'profile') return topActive === 'profile' || topActive === 'settings';
  return topActive === key;
}

export default function PhoneTabBar({ topActive, onSelect }) {
  return (
    <View style={styles.dock} pointerEvents="box-none">
      <View style={styles.bar}>
        {TABS.map((tab) => {
          const Icon = tab.icon;
          const active = tabIsActive(tab.key, topActive);
          if (tab.plus) {
            return (
              <Pressable
                key={tab.key}
                accessibilityRole="button"
                accessibilityLabel={tab.label}
                onPress={() => onSelect?.(tab.key)}
                style={styles.plusButton}
              >
                <Icon size={22} color="#FFFFFF" strokeWidth={2.4} />
              </Pressable>
            );
          }
          return (
            <Pressable
              key={tab.key}
              accessibilityRole="button"
              accessibilityLabel={tab.label}
              onPress={() => onSelect?.(tab.key)}
              style={styles.tab}
            >
              <Icon size={22} color={active ? '#4EA8DF' : '#94A3B8'} strokeWidth={active ? 2.4 : 2} />
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  dock: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: 0,
    alignItems: 'center',
    paddingHorizontal: 12,
    paddingBottom: 10,
    zIndex: 80,
    ...(Platform.OS === 'web' && {
      position: 'fixed',
      paddingBottom: 'calc(10px + env(safe-area-inset-bottom))',
    }),
  },
  bar: {
    width: '100%',
    maxWidth: 420,
    minHeight: 64,
    borderRadius: 28,
    backgroundColor: '#FFFFFF',
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    paddingHorizontal: 8,
    ...(Platform.OS === 'web' && {
      boxShadow: '0 8px 28px rgba(15, 23, 42, 0.12)',
    }),
  },
  tab: {
    flex: 1,
    minHeight: 48,
    alignItems: 'center',
    justifyContent: 'center',
  },
  plusButton: {
    width: 48,
    height: 48,
    borderRadius: 24,
    backgroundColor: '#4EA8DF',
    alignItems: 'center',
    justifyContent: 'center',
    marginHorizontal: 2,
  },
});
