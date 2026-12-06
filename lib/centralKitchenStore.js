'use strict';

const { randomUUID } = require('crypto');
const {
  initBucketOps,
  opsStateExtras,
  deductForDispatch,
  enrichProducts,
} = require('./centralKitchenOpsStore');

function money3(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Number(n.toFixed(3));
}

function parsePrice(raw) {
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) return null;
  return money3(n);
}

function parseQty(raw) {
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) return null;
  return Math.floor(n);
}

function normalizeProduct(row) {
  const recipe = Array.isArray(row.recipe) ? row.recipe : [];
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || '').trim(),
    unitPrice: money3(row.unitPrice ?? row.unit_price),
    recipe: recipe.map((line) => ({
      rawMaterialId: String(line.rawMaterialId || line.raw_material_id || ''),
      doughBatchId: line.doughBatchId || line.dough_batch_id
        ? String(line.doughBatchId || line.dough_batch_id)
        : undefined,
      doughBatchName: line.doughBatchName || line.dough_batch_name || line.componentLabel,
      prepItemId: line.prepItemId || line.prep_item_id
        ? String(line.prepItemId || line.prep_item_id)
        : undefined,
      prepItemName: line.prepItemName || line.prep_item_name,
      consumptionUom: line.consumptionUom || line.consumption_uom || line.uom,
      qtyPerUnit: Number(line.qtyPerUnit ?? line.qty_per_unit ?? 0),
    })),
    unitCost: money3(row.unitCost ?? row.unit_cost ?? 0),
    updatedAt: row.updatedAt || row.updated_at || new Date().toISOString(),
  };
}

function normalizeBranch(row) {
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || '').trim(),
    openBalance: money3(row.openBalance ?? row.open_balance ?? 0),
    updatedAt: row.updatedAt || row.updated_at || new Date().toISOString(),
  };
}

function findRestaurantBucket(all, restaurantId) {
  const rid = String(restaurantId);
  let bucket = all.find((row) => String(row.restaurant_id || row.restaurantId) === rid);
  if (!bucket) {
    bucket = {
      restaurant_id: rid,
      products: [],
      branches: [],
      dispatches: [],
      settlements: [],
    };
    all.push(bucket);
  }
  bucket.products = Array.isArray(bucket.products) ? bucket.products : [];
  bucket.branches = Array.isArray(bucket.branches) ? bucket.branches : [];
  bucket.dispatches = Array.isArray(bucket.dispatches) ? bucket.dispatches : [];
  bucket.settlements = Array.isArray(bucket.settlements) ? bucket.settlements : [];
  initBucketOps(bucket);
  return bucket;
}

function nextInvoiceNo(dispatches) {
  const stamp = new Date().toISOString().slice(0, 10).replace(/-/g, '');
  const count =
    dispatches.filter((row) => String(row.invoiceNo || '').includes(stamp)).length + 1;
  return `CK-${stamp}-${String(count).padStart(4, '0')}`;
}

function buildStateResponse(bucket) {
  const openTotal = bucket.branches.reduce(
    (sum, branch) => sum + money3(branch.openBalance),
    0,
  );
  const ops = opsStateExtras(bucket);
  return {
    restaurantId: bucket.restaurant_id,
    products: ops.products.map(normalizeProduct).filter((p) => p.name),
    branches: bucket.branches.map(normalizeBranch).filter((b) => b.name),
    dispatches: bucket.dispatches.slice(0, 200),
    settlements: bucket.settlements.slice(0, 200),
    openTotal,
    rawMaterials: ops.rawMaterials,
    suppliers: ops.suppliers,
    purchases: ops.purchases,
    supplierPayments: ops.supplierPayments,
    operatingExpenses: ops.operatingExpenses,
    stockAlerts: ops.stockAlerts,
    rawShortagePlan: ops.rawShortagePlan,
    doughBatches: ops.doughBatches || [],
    prepItems: ops.prepItems || [],
  };
}

function upsertProduct(bucket, body) {
  const name = String(body.name || '').trim();
  const unitPrice = parsePrice(body.unitPrice ?? body.unit_price);
  if (!name) throw Object.assign(new Error('اسم المنتج مطلوب'), { code: 400 });
  if (unitPrice == null) throw Object.assign(new Error('السعر غير صالح'), { code: 400 });
  const id = String(body.id || '').trim();
  const now = new Date().toISOString();
  if (id) {
    const index = bucket.products.findIndex((row) => String(row.id) === id);
    if (index < 0) throw Object.assign(new Error('المنتج غير موجود'), { code: 404 });
    bucket.products[index] = normalizeProduct({
      ...bucket.products[index],
      name,
      unitPrice,
      recipe: Array.isArray(body.recipe) ? body.recipe : bucket.products[index].recipe,
      updatedAt: now,
    });
    return bucket.products[index];
  }
  const record = normalizeProduct({
    id: randomUUID(),
    name,
    unitPrice,
    recipe: Array.isArray(body.recipe) ? body.recipe : [],
    updatedAt: now,
  });
  bucket.products.push(record);
  return record;
}

function deleteProduct(bucket, productId) {
  const before = bucket.products.length;
  bucket.products = bucket.products.filter((row) => String(row.id) !== String(productId));
  if (bucket.products.length === before) {
    throw Object.assign(new Error('المنتج غير موجود'), { code: 404 });
  }
}

function upsertBranch(bucket, body) {
  const name = String(body.name || '').trim();
  if (!name) throw Object.assign(new Error('اسم الفرع مطلوب'), { code: 400 });
  const id = String(body.id || '').trim();
  const now = new Date().toISOString();
  if (id) {
    const index = bucket.branches.findIndex((row) => String(row.id) === id);
    if (index < 0) throw Object.assign(new Error('الفرع غير موجود'), { code: 404 });
    bucket.branches[index] = normalizeBranch({
      ...bucket.branches[index],
      name,
      updatedAt: now,
    });
    return bucket.branches[index];
  }
  const record = normalizeBranch({
    id: randomUUID(),
    name,
    openBalance: 0,
    updatedAt: now,
  });
  bucket.branches.push(record);
  return record;
}

function deleteBranch(bucket, branchId) {
  const branch = bucket.branches.find((row) => String(row.id) === String(branchId));
  if (!branch) throw Object.assign(new Error('الفرع غير موجود'), { code: 404 });
  if (money3(branch.openBalance) > 0.0005) {
    throw Object.assign(new Error('لا يمكن حذف فرع عليه رصيد مفتوح — صفِّ الحساب أولاً'), {
      code: 400,
    });
  }
  bucket.branches = bucket.branches.filter((row) => String(row.id) !== String(branchId));
}

function createDispatch(bucket, body) {
  const branchId = String(body.branchId || body.branch_id || '').trim();
  if (!branchId) throw Object.assign(new Error('اختر الفرع'), { code: 400 });
  const branch = bucket.branches.find((row) => String(row.id) === branchId);
  if (!branch) throw Object.assign(new Error('الفرع غير موجود'), { code: 404 });
  const rawLines = Array.isArray(body.lines) ? body.lines : [];
  if (!rawLines.length) throw Object.assign(new Error('أضف صنفاً واحداً على الأقل'), { code: 400 });

  const lines = [];
  let total = 0;
  for (const raw of rawLines) {
    const productId = String(raw.productId || raw.product_id || '').trim();
    const product = bucket.products.find((row) => String(row.id) === productId);
    if (!product) throw Object.assign(new Error('منتج غير موجود'), { code: 400 });
    const qty = parseQty(raw.quantity ?? raw.qty);
    if (qty == null) throw Object.assign(new Error('كمية غير صالحة'), { code: 400 });
    const unitPrice = parsePrice(raw.unitPrice ?? raw.unit_price) ?? money3(product.unitPrice);
    const lineTotal = money3(unitPrice * qty);
    total = money3(total + lineTotal);
    lines.push({
      productId,
      productName: product.name,
      quantity: qty,
      unitPrice,
      lineTotal,
    });
  }
  if (total <= 0) throw Object.assign(new Error('إجمالي الفاتورة غير صالح'), { code: 400 });

  const cogsTotal = deductForDispatch(bucket, lines);
  const record = {
    id: randomUUID(),
    invoiceNo: nextInvoiceNo(bucket.dispatches),
    branchId,
    branchName: branch.name,
    lines,
    total,
    cogsTotal,
    createdAt: new Date().toISOString(),
    note: String(body.note || '').trim(),
  };
  bucket.dispatches.unshift(record);
  branch.openBalance = money3(money3(branch.openBalance) + total);
  branch.updatedAt = record.createdAt;
  return record;
}

function settleBalances(bucket, body) {
  const branchId = String(body.branchId || body.branch_id || '').trim();
  const settleAll = body.all === true || body.settleAll === true;
  const note = String(body.note || '').trim();
  const now = new Date().toISOString();
  const settlements = [];
  const targets = settleAll
    ? bucket.branches.filter((b) => money3(b.openBalance) > 0.0005)
    : bucket.branches.filter((b) => String(b.id) === branchId);

  if (!settleAll && !branchId) {
    throw Object.assign(new Error('حدد فرعاً أو اختر تصفية الجميع'), { code: 400 });
  }
  if (!settleAll && targets.length === 0) {
    throw Object.assign(new Error('الفرع غير موجود'), { code: 404 });
  }

  const paymentRaw = body.paymentAmount ?? body.payment_amount ?? body.amount;
  const payInput =
    paymentRaw != null && paymentRaw !== '' ? money3(Number(paymentRaw)) : null;
  const forceFull = body.full === true || body.fullSettlement === true;
  const partialMode = !forceFull && payInput != null;

  function pushSettlement(branch, openBefore, paid, noteText) {
    const remaining = money3(openBefore - paid);
    const kind = remaining <= 0.0005 ? 'full' : 'partial';
    const record = {
      id: randomUUID(),
      branchId: branch.id,
      branchName: branch.name,
      amount: paid,
      paidAmount: paid,
      previousBalance: openBefore,
      remainingBalance: kind === 'full' ? 0 : remaining,
      kind,
      closedAt: now,
      note: noteText,
      scope: settleAll ? 'all_branches' : 'single_branch',
    };
    bucket.settlements.unshift(record);
    settlements.push(record);
    branch.openBalance = kind === 'full' ? 0 : remaining;
    branch.updatedAt = now;
    return paid;
  }

  const activeTargets = targets.filter((b) => money3(b.openBalance) > 0.0005);

  let totalClosed = 0;

  if (partialMode) {
    if (payInput <= 0.0005) {
      throw Object.assign(new Error('مبلغ الدفعة يجب أن يكون أكبر من صفر'), {
        code: 400,
      });
    }

    if (settleAll) {
      const totalOpen = activeTargets.reduce(
        (sum, row) => money3(sum + money3(row.openBalance)),
        0
      );
      if (payInput > totalOpen + 0.0005) {
        throw Object.assign(
          new Error('مبلغ الدفعة لا يمكن أن يتجاوز إجمالي الرصيد المفتوح'),
          { code: 400 }
        );
      }
      if (payInput >= totalOpen - 0.0005) {
        for (const branch of activeTargets) {
          const openBefore = money3(branch.openBalance);
          totalClosed = money3(
            totalClosed + pushSettlement(branch, openBefore, openBefore, note)
          );
        }
      } else {
        let allocated = 0;
        for (let i = 0; i < activeTargets.length; i += 1) {
          const branch = activeTargets[i];
          const openBefore = money3(branch.openBalance);
          let paid =
            i === activeTargets.length - 1
              ? money3(payInput - allocated)
              : money3(payInput * (openBefore / totalOpen));
          if (paid > openBefore) paid = openBefore;
          allocated = money3(allocated + paid);
          totalClosed = money3(totalClosed + pushSettlement(branch, openBefore, paid, note));
        }
      }
    } else {
      const branch = activeTargets[0];
      if (!branch) {
        throw Object.assign(new Error('الفرع غير موجود'), { code: 404 });
      }
      const openBefore = money3(branch.openBalance);
      if (payInput > openBefore + 0.0005) {
        throw Object.assign(
          new Error('مبلغ الدفعة لا يمكن أن يتجاوز الرصيد المفتوح'),
          { code: 400 }
        );
      }
      const paid =
        payInput >= openBefore - 0.0005 ? openBefore : money3(payInput);
      totalClosed = money3(totalClosed + pushSettlement(branch, openBefore, paid, note));
    }
  } else {
    for (const branch of activeTargets) {
      const openBefore = money3(branch.openBalance);
      totalClosed = money3(
        totalClosed + pushSettlement(branch, openBefore, openBefore, note)
      );
    }
  }
  if (!settlements.length) {
    throw Object.assign(new Error('لا يوجد رصيد مفتوح للتصفية'), { code: 400 });
  }
  return { settlements, totalClosed };
}

module.exports = {
  money3,
  findRestaurantBucket,
  buildStateResponse,
  upsertProduct,
  deleteProduct,
  upsertBranch,
  deleteBranch,
  createDispatch,
  settleBalances,
};