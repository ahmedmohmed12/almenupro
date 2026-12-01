'use strict';

function auditActorFromAuth(auth) {
  if (!auth) return null;
  return {
    staffId: auth.staffId ? String(auth.staffId) : null,
    staffName: auth.staffName ? String(auth.staffName) : null,
    role: auth.role ? String(auth.role) : null,
    roleId: auth.roleId ? String(auth.roleId) : null,
    email: auth.email ? String(auth.email) : null,
  };
}

function enrichPurchaseOnCreate(body, auth, branchId) {
  const actor = auditActorFromAuth(auth);
  const now = new Date().toISOString();
  return {
    ...body,
    branchId: body.branchId || body.branch_id || branchId,
    notes: String(body.notes || body.note || '').trim(),
    purchaseDate: body.purchaseDate || body.purchase_date || body.documentDate || now.slice(0, 10),
    submittedBy: actor,
    submittedAt: now,
    createdBy: actor,
  };
}

function enrichPurchaseOnPost(purchase, auth) {
  const actor = auditActorFromAuth(auth);
  const now = new Date().toISOString();
  return {
    ...purchase,
    postedAt: now,
    postedBy: actor,
    approvedBy: auth?.staffId || auth?.role || purchase.approvedBy,
    closedBy: actor,
  };
}

module.exports = {
  auditActorFromAuth,
  enrichPurchaseOnCreate,
  enrichPurchaseOnPost,
};