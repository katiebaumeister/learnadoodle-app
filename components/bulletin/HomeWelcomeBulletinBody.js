import React from 'react';
import { View, Text, StyleSheet, Platform } from 'react-native';
import {
  CalendarDays,
  GraduationCap,
  Home,
  Library,
  Lightbulb,
  MessageCircle,
  UserCircle,
} from 'lucide-react';
import { HOME_GETTING_STARTED_ITEMS, HOME_WELCOME_INTRO } from '../../lib/homeWelcomeBulletin';

const ICON_BY_KEY = {
  home: Home,
  messages: MessageCircle,
  planner: CalendarDays,
  subjects: GraduationCap,
  materials: Library,
  'school-year': UserCircle,
};

const GETTING_STARTED = HOME_GETTING_STARTED_ITEMS.map((item) => ({
  ...item,
  Icon: ICON_BY_KEY[item.key] || MessageCircle,
  iconColor: item.iconTint || '#4EA8DF',
  iconBg: item.iconBg || 'rgba(78, 168, 223, 0.12)',
}));

export default function HomeWelcomeBulletinBody({ textStyle = null, compact = false }) {
  const bodyStyle = textStyle || styles.bodyText;

  if (compact) {
    return (
      <View style={styles.wrap}>
        <Text style={bodyStyle}>{HOME_WELCOME_INTRO}</Text>
      </View>
    );
  }

  return (
    <View style={styles.wrap}>
      <Text style={bodyStyle}>{HOME_WELCOME_INTRO}</Text>
      <Text style={[bodyStyle, styles.sectionHeading]}>Getting Started</Text>
      <View style={styles.list}>
        {GETTING_STARTED.map(({ Icon, iconColor, iconBg, title, description }) => (
          <View key={title} style={styles.row}>
            <View style={[styles.iconWrap, { backgroundColor: iconBg }]}>
              <Icon size={16} color={iconColor} strokeWidth={2.25} />
            </View>
            <View style={styles.copy}>
              <Text style={[bodyStyle, styles.itemTitle]}>{title}</Text>
              <Text style={[bodyStyle, styles.itemDescription]}>{description}</Text>
            </View>
          </View>
        ))}
      </View>
      <View style={styles.tipRow}>
        <View style={styles.tipIconWrap}>
          <Lightbulb size={14} color="#334155" strokeWidth={2.25} />
        </View>
        <Text style={[bodyStyle, styles.tipText]}>
          <Text style={styles.tipLabel}>Tip: </Text>
          You can dismiss this message at any time.
        </Text>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  wrap: {
    marginTop: 0,
  },
  bodyText: {
    fontSize: 14,
    lineHeight: 20,
    fontWeight: '400',
    color: '#334155',
    ...(Platform.OS === 'web' && {
      fontFamily: '"League Spartan", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif',
    }),
  },
  sectionHeading: {
    fontWeight: '500',
    color: '#334155',
    marginTop: 7,
  },
  list: {
    gap: 22,
    marginTop: 6,
  },
  row: {
    flexDirection: 'row',
    alignItems: 'flex-start',
    gap: 12,
  },
  iconWrap: {
    width: 32,
    height: 32,
    borderRadius: 16,
    alignItems: 'center',
    justifyContent: 'center',
    flexShrink: 0,
    marginTop: 1,
  },
  copy: {
    flex: 1,
    minWidth: 0,
    gap: 2,
  },
  itemTitle: {
    fontWeight: '600',
    color: '#374151',
    ...(Platform.OS === 'web' && {
      fontFamily: '"League Spartan", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif',
    }),
  },
  itemDescription: {
    fontWeight: '400',
    color: '#475569',
    ...(Platform.OS === 'web' && {
      fontFamily: '"League Spartan", -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif',
    }),
  },
  tipRow: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 10,
    marginTop: 12,
    paddingTop: 14,
    borderTopWidth: 1,
    borderTopColor: '#E2E8F0',
  },
  tipIconWrap: {
    width: 28,
    height: 28,
    borderRadius: 14,
    alignItems: 'center',
    justifyContent: 'center',
    flexShrink: 0,
  },
  tipText: {
    flex: 1,
    minWidth: 0,
  },
  tipLabel: {
    fontWeight: '600',
  },
});
