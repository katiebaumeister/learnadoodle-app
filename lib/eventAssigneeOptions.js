function normalizeRole(value) {
  return String(value || '')
    .trim()
    .toLowerCase();
}

/**
 * Build optional event assignees: children + parents/tutors, with current user labeled Myself.
 * Children keep children.id; adults use user_id (fallback member.id).
 */
export function buildEventAssigneeOptions({
  children = [],
  members = [],
  currentUserId = null,
  currentChildId = null,
  childInviteSummaries = null,
} = {}) {
  const options = [];
  const seen = new Set();
  const selfUserId = currentUserId ? String(currentUserId) : '';
  const selfChildId = currentChildId ? String(currentChildId) : '';
  const summaries =
    childInviteSummaries && typeof childInviteSummaries === 'object' ? childInviteSummaries : {};
  const memberList = Array.isArray(members) ? members : [];

  for (const child of Array.isArray(children) ? children : []) {
    const id = String(child?.id || '').trim();
    if (!id || seen.has(id)) continue;
    seen.add(id);
    const summary = summaries[id] || null;
    const member = memberList.find((m) => {
      const mChild = m?.child_id != null ? String(m.child_id) : '';
      const mId = m?.id != null ? String(m.id) : '';
      return (mChild && mChild === id) || (mId && mId === id);
    }) || null;
    const inviteStatusRaw = String(
      summary?.invite_status || member?.invite_status || ''
    )
      .trim()
      .toLowerCase();
    const inviteStatus = inviteStatusRaw === 'connected' ? 'accepted' : inviteStatusRaw || 'none';
    const rawName = String(child.first_name || child.name || 'Unknown').trim() || 'Unknown';
    const isSelf = !!selfChildId && selfChildId === id;
    options.push({
      id: child.id,
      child_id: child.id,
      first_name: isSelf ? 'Myself' : rawName,
      name: isSelf ? 'Myself' : rawName,
      avatar: child.avatar || child.avatar_url || null,
      avatar_url: child.avatar_url || child.avatar || null,
      role: 'child',
      member_role: 'child',
      invite_status: inviteStatus,
    });
  }

  for (const member of memberList) {
    const role = normalizeRole(member.member_role || member.role);
    if (role === 'child' || role === 'student') continue;
    if (member.child_id) continue;
    const id = String(member.user_id || member.id || '').trim();
    if (!id || seen.has(id)) continue;
    seen.add(id);
    const isSelf =
      !!selfUserId &&
      (String(member.user_id || '') === selfUserId || String(member.id || '') === selfUserId);
    const fallback = role === 'tutor' || role === 'teacher' ? 'Tutor' : 'Parent';
    const rawName =
      String(member.display_name || member.name || member.email || fallback).trim() || fallback;
    options.push({
      id,
      user_id: member.user_id || null,
      first_name: isSelf ? 'Myself' : rawName,
      name: isSelf ? 'Myself' : rawName,
      avatar: member.avatar || member.avatar_url || null,
      avatar_url: member.avatar_url || member.avatar || null,
      role: role || 'parent',
      member_role: role || 'parent',
    });
  }

  return options;
}

export function labelAssigneeName(member, { currentUserId = null, currentChildId = null } = {}) {
  const role = normalizeRole(member?.member_role || member?.role);
  const id = String(member?.id || '').trim();
  const userId = String(member?.user_id || '').trim();
  const raw = String(member?.name || member?.first_name || 'Member').trim() || 'Member';
  if ((role === 'child' || role === 'student') && currentChildId && id === String(currentChildId)) {
    return 'Myself';
  }
  if (currentUserId) {
    const self = String(currentUserId);
    if (userId === self || id === self) return 'Myself';
  }
  return raw;
}
