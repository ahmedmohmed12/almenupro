'use strict';

const { randomUUID } = require('crypto');

function money3(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Number(n.toFixed(3));
}

function qty3(value) {
  const n = Number(value);
  if (!Number.isFinite(n) || n < 0) return 0;
  return Number(n.toFixed(3));
}

function initBucketOps(bucket) {
  bucket.rawMaterials = Array.isArray(bucket.rawMaterials) ? bucket.rawMaterials : [];
  bucket.suppliers = Array.isArray(bucket.suppliers) ? bucket.suppliers : [];
  bucket.purchases = Array.isArray(bucket.purchases) ? bucket.purchases : [];
  bucket.supplierPayments = Array.isArray(bucket.supplierPayments) ? bucket.supplierPayments : [];
  bucket.operatingExpenses = Array.isArray(bucket.operatingExpenses)
    ? bucket.operatingExpenses
    : [];
  bucket.doughBatches = Array.isArray(bucket.doughBatches) ? bucket.doughBatches : [];
  bucket.prepItems = Array.isArray(bucket.prepItems) ? bucket.prepItems : [];
}

function prepQtyToRecipeBase(prep, qty, consumptionUom) {
  const q = qty3(qty);
  const base = String(prep?.recipeUom || prep?.yieldUom || 'g')
    .trim()
    .toLowerCase();
  const uom = String(consumptionUom || base)
    .trim()
    .toLowerCase();
  if (uom === base) return q;
  if (base === 'g' && uom === 'kg') return qty3(q * 1000);
  if (base === 'kg' && uom === 'g') return qty3(q / 1000);
  if (base === 'ml' && uom === 'l') return qty3(q * 1000);
  if (base === 'l' && uom === 'ml') return qty3(q / 1000);
  if (
    (uom === 'unit' || uom === 'piece' || uom === 'pcs' || uom === 'حبة') &&
    prep.totalYieldQty > 0
  ) {
    return qty3(q * qty3(prep.totalYieldQty));
  }
  return q;
}

function normalizePrepLines(linesIn, rawById) {
  const lines = [];
  for (const line of Array.isArray(linesIn) ? linesIn : []) {
    const rawId = String(line.rawMaterialId || line.raw_material_id || '').trim();
    const raw = rawById?.get(rawId);
    const qRecipe = qty3(line.qty ?? line.qtyInRecipeUom ?? 0);
    const lineCost = raw
      ? money3(unitCostPerRecipeUom(raw) * qRecipe)
      : money3(line.lineCost ?? 0);
    lines.push({
      rawMaterialId: rawId,
      name: raw?.name || line.name || '',
      qty: qRecipe,
      lineCost,
    });
  }
  return lines;
}

function normalizePrepItem(row, rawById) {
  const recipeUom = String(row.recipeUom || row.recipe_uom || row.yieldUom || 'g').trim();
  const totalYieldQty = qty3(row.totalYieldQty ?? row.total_yield_qty ?? 0);
  let totalCost = money3(row.totalCost ?? row.total_cost ?? 0);
  const lines = normalizePrepLines(row.lines, rawById);
  if (lines.length && totalCost <= 0) {
    totalCost = money3(lines.reduce((s, l) => money3(s + l.lineCost), 0));
  }
  const costPerRecipeUom =
    row.costPerRecipeUom != null
      ? money3(row.costPerRecipeUom)
      : totalYieldQty > 0.0005
        ? money3(totalCost / totalYieldQty)
        : 0;
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || '').trim(),
    itemType: 'PREP',
    doughBatchId: row.doughBatchId ? String(row.doughBatchId) : null,
    lines,
    totalCost,
    totalYieldQty,
    yieldUom: String(row.yieldUom || row.yield_uom || recipeUom).trim(),
    recipeUom,
    costPerRecipeUom,
    currentQty: qty3(row.currentQty ?? row.current_qty ?? 0),
    lastProduction: row.lastProduction || row.last_production || null,
    updatedAt: row.updatedAt || new Date().toISOString(),
  };
}

function prepRawById(bucket) {
  return new Map(bucket.rawMaterials.map((r) => [String(r.id), normalizeRaw(r)]));
}

function prepById(bucket, prepId) {
  initBucketOps(bucket);
  const rawById = prepRawById(bucket);
  const row = bucket.prepItems.find((p) => String(p.id) === String(prepId));
  return row ? normalizePrepItem(row, rawById) : null;
}

function prepLineCost(bucket, prepId, qty, consumptionUom) {
  const prep = prepById(bucket, prepId);
  if (!prep) return 0;
  const qBase = prepQtyToRecipeBase(prep, qty, consumptionUom);
  return money3(qBase * prep.costPerRecipeUom);
}

function syncPrepItemFromDoughBatch(bucket, batch) {
  initBucketOps(bucket);
  const rawById = prepRawById(bucket);
  const normalized =
    typeof batch.totalCost === 'number' && Array.isArray(batch.lines)
      ? batch
      : normalizeDoughBatch(batch, rawById);
  const existingIdx = bucket.prepItems.findIndex(
    (p) => String(p.doughBatchId) === String(normalized.id),
  );
  const prepId =
    existingIdx >= 0
      ? String(bucket.prepItems[existingIdx].id)
      : normalized.prepItemId || randomUUID();
  const prior = existingIdx >= 0 ? bucket.prepItems[existingIdx] : null;
  const prep = normalizePrepItem(
    {
      id: prepId,
      name: normalized.name,
      doughBatchId: normalized.id,
      lines: normalized.lines,
      totalCost: normalized.totalCost,
      totalYieldQty: normalized.totalYieldQty,
      yieldUom: normalized.yieldUom || 'g',
      recipeUom: normalized.yieldUom || 'g',
      costPerRecipeUom: normalized.costPerYieldUnit,
      currentQty: prior?.currentQty ?? 0,
      updatedAt: new Date().toISOString(),
    },
    rawById,
  );
  if (existingIdx >= 0) bucket.prepItems[existingIdx] = prep;
  else bucket.prepItems.unshift(prep);
  const batchIdx = bucket.doughBatches.findIndex((b) => String(b.id) === String(normalized.id));
  if (batchIdx >= 0) {
    bucket.doughBatches[batchIdx] = { ...bucket.doughBatches[batchIdx], prepItemId: prepId };
  }
  return prep;
}

function normalizeDoughBatch(row, rawById) {
  const linesIn = Array.isArray(row.lines) ? row.lines : [];
  const lines = [];
  let totalCost = 0;
  for (const line of linesIn) {
    const rawId = String(line.rawMaterialId || line.raw_material_id || '').trim();
    const raw = rawById?.get(rawId);
    const qRecipe = qty3(line.qty ?? line.qtyInRecipeUom ?? line.qty_in_recipe_uom ?? 0);
    const lineCost = raw
      ? money3(unitCostPerRecipeUom(raw) * qRecipe)
      : money3(line.lineCost ?? 0);
    totalCost = money3(totalCost + lineCost);
    lines.push({
      rawMaterialId: rawId,
      name: raw?.name || line.name || '',
      qty: qRecipe,
      lineCost,
    });
  }
  const totalYieldQty = qty3(
    row.totalYieldQty ?? row.total_yield_qty ?? row.totalYieldGrams ?? 1000,
  );
  if (totalCost <= 0 && row.totalCost != null) {
    totalCost = money3(row.totalCost);
  }
  const costPerYieldUnit =
    totalYieldQty > 0.0005 ? money3(totalCost / totalYieldQty) : 0;
  const allocations = Array.isArray(row.allocations)
    ? row.allocations.map((a) => ({
        productId: String(a.productId || a.product_id || ''),
        productName: String(a.productName || a.product_name || '').trim(),
        qtyPerUnit: qty3(a.qtyPerUnit ?? a.qty_per_unit ?? 0),
        doughCostPerUnit: money3(
          (a.doughCostPerUnit ?? a.dough_cost_per_unit) != null
            ? a.doughCostPerUnit ?? a.dough_cost_per_unit
            : costPerYieldUnit * qty3(a.qtyPerUnit ?? a.qty_per_unit ?? 0),
        ),
      }))
    : [];
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || 'عجنة').trim(),
    yieldUom: String(row.yieldUom || row.yield_uom || 'g').trim(),
    lines,
    totalCost,
    totalYieldQty,
    costPerYieldUnit,
    allocations,
    updatedAt: row.updatedAt || new Date().toISOString(),
  };
}

function doughBatchById(bucket, batchId) {
  initBucketOps(bucket);
  const rawById = new Map(bucket.rawMaterials.map((r) => [String(r.id), normalizeRaw(r)]));
  const batch = bucket.doughBatches.find((b) => String(b.id) === String(batchId));
  return batch ? normalizeDoughBatch(batch, rawById) : null;
}

function doughLineCost(bucket, batchId, qtyPerUnit) {
  const batch = doughBatchById(bucket, batchId);
  if (!batch || qtyPerUnit <= 0) return 0;
  return money3(batch.costPerYieldUnit * qty3(qtyPerUnit));
}

function defaultPurchasingUnits(storageUom) {
  return [{ id: 'default', name: storageUom, factorToStorage: 1 }];
}

function normalizePurchasingUnits(raw, storageUom) {
  if (Array.isArray(raw.purchasingUnits) && raw.purchasingUnits.length) {
    return raw.purchasingUnits.map((u, i) => ({
      id: String(u.id || `pu_${i}`),
      name: String(u.name || storageUom).trim(),
      factorToStorage: qty3(u.factorToStorage ?? u.factor_to_storage ?? 1) || 1,
    }));
  }
  const legacyFactor = qty3(raw.purchaseToStorageFactor ?? raw.purchase_to_storage_factor ?? 1) || 1;
  const purchaseName = String(raw.purchaseUom || raw.purchase_uom || storageUom).trim();
  if (legacyFactor !== 1 || purchaseName !== storageUom) {
    return [{ id: 'default', name: purchaseName, factorToStorage: legacyFactor }];
  }
  return defaultPurchasingUnits(storageUom);
}

function normalizeRaw(row) {
  const storageUom = String(row.storageUom || row.storage_uom || row.unit || row.uom || 'kg').trim();
  const recipeUom = String(
    row.recipeUom || row.recipe_uom || row.ingredientUom || row.ingredient_uom || storageUom,
  ).trim();
  const storageToRecipeFactor =
    qty3(
      row.storageToRecipeFactor ??
        row.storage_to_recipe_factor ??
        row.conversionFactor ??
        row.conversion_factor ??
        1,
    ) || 1;
  const minStock = qty3(row.minStockAlert ?? row.minStock ?? row.min_stock ?? 0);
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || '').trim(),
    category: String(row.category || 'خام').trim(),
    itemType: String(row.itemType || row.item_type || 'RAW').trim(),
    unit: storageUom,
    storageUom,
    recipeUom,
    ingredientUom: recipeUom,
    storageToRecipeFactor,
    conversionFactor: storageToRecipeFactor,
    purchasingUnits: normalizePurchasingUnits(row, storageUom),
    unitPresetId: row.unitPresetId ? String(row.unitPresetId) : null,
    currentQty: qty3(row.currentQty ?? row.current_qty ?? 0),
    unitCost: money3(row.unitCost ?? row.unit_cost ?? row.avgCost ?? 0),
    avgCost: money3(row.unitCost ?? row.unit_cost ?? row.avgCost ?? 0),
    minStock,
    minStockAlert: minStock,
    updatedAt: row.updatedAt || new Date().toISOString(),
  };
}

function recipeQtyToStorage(qtyRecipe, raw) {
  const factor = qty3(raw.storageToRecipeFactor ?? raw.conversionFactor ?? 1) || 1;
  if (factor <= 0) return qty3(qtyRecipe);
  return qty3(qtyRecipe / factor);
}

function unitCostPerRecipeUom(raw) {
  const factor = qty3(raw.storageToRecipeFactor ?? raw.conversionFactor ?? 1) || 1;
  const perStorage = money3(raw.unitCost ?? raw.avgCost ?? 0);
  if (factor <= 0) return perStorage;
  return money3(perStorage / factor);
}

function resolvePurchaseLineToStorage(raw, row) {
  const qtyPurchase = qty3(row.qty ?? row.qtyInPurchaseUom ?? row.qty_in_purchase_uom ?? 0);
  const unitCostPurchase = money3(row.unitCost ?? row.unit_cost ?? row.unitCostInPurchaseUom ?? 0);
  let factor = 1;
  const puId = row.purchaseUnitId || row.purchase_unit_id;
  const units = Array.isArray(raw.purchasingUnits) ? raw.purchasingUnits : [];
  if (puId) {
    const pu = units.find((u) => String(u.id) === String(puId));
    if (pu) factor = qty3(pu.factorToStorage) || 1;
  } else {
    factor = qty3(row.purchaseToStorageFactor ?? row.purchase_to_storage_factor ?? 1) || 1;
  }
  const qtyStorage = qty3(qtyPurchase * factor);
  const unitCostStorage = factor > 0 ? money3(unitCostPurchase / factor) : unitCostPurchase;
  return { qtyStorage, unitCostStorage };
}

function normalizeSupplier(row) {
  return {
    id: String(row.id || randomUUID()),
    name: String(row.name || '').trim(),
    phone: String(row.phone || '').trim(),
    notes: String(row.notes || '').trim(),
    updatedAt: row.updatedAt || new Date().toISOString(),
  };
}

function recipeCost(product, rawById, bucket) {
  const recipe = Array.isArray(product.recipe) ? product.recipe : [];
  let total = 0;
  for (const line of recipe) {
    const qInput = qty3(line.qtyPerUnit ?? line.qty_per_unit ?? 0);
    const prepId = line.prepItemId || line.prep_item_id;
    if (prepId && bucket) {
      const uom = line.consumptionUom || line.consumption_uom || line.uom;
      total = money3(total + prepLineCost(bucket, prepId, qInput, uom));
      continue;
    }
    const doughId = line.doughBatchId || line.dough_batch_id;
    if (doughId && bucket) {
      total = money3(total + doughLineCost(bucket, doughId, qInput));
      continue;
    }
    const raw = rawById.get(String(line.rawMaterialId || line.raw_material_id));
    if (!raw) continue;
    total = money3(total + money3(unitCostPerRecipeUom(raw)) * qInput);
  }
  return total;
}

function enrichProducts(bucket) {
  const rawById = new Map(bucket.rawMaterials.map((r) => [String(r.id), normalizeRaw(r)]));
  return bucket.products.map((p) => {
    const recipe = Array.isArray(p.recipe) ? p.recipe : [];
    const unitCost = recipe.length
      ? recipeCost(p, rawById, bucket)
      : money3(p.unitCost ?? 0);
    return { ...p, recipe, unitCost };
  });
}

function stockAlerts(bucket) {
  const low = [];
  const out = [];
  for (const raw of bucket.rawMaterials.map(normalizeRaw)) {
    if (raw.currentQty <= 0.0005) out.push(raw);
    else if (raw.minStock > 0 && raw.currentQty <= raw.minStock) low.push(raw);
  }
  return { low, out, count: low.length + out.length };
}

/** تقدير احتياج خام من وصفات المحضّر (دفعة واحدة لكل صنف) ومن خامات وصفات الأصناف. */
function rawDemandShortages(bucket) {
  initBucketOps(bucket);
  const rawById = prepRawById(bucket);
  const demandPrepRecipe = new Map();
  const demandProductRecipe = new Map();

  for (const row of bucket.prepItems) {
    const prep = normalizePrepItem(row, rawById);
    for (const line of prep.lines) {
      const id = String(line.rawMaterialId);
      demandPrepRecipe.set(id, qty3((demandPrepRecipe.get(id) || 0) + line.qty));
    }
  }

  for (const product of bucket.products) {
    const recipe = Array.isArray(product.recipe) ? product.recipe : [];
    for (const row of recipe) {
      if (row.prepItemId || row.prep_item_id || row.doughBatchId || row.dough_batch_id) continue;
      const id = String(row.rawMaterialId || row.raw_material_id || '').trim();
      if (!id) continue;
      const q = qty3(row.qtyPerUnit ?? row.qty_per_unit ?? 0);
      demandProductRecipe.set(id, qty3((demandProductRecipe.get(id) || 0) + q));
    }
  }

  const items = [];
  for (const raw of bucket.rawMaterials.map(normalizeRaw)) {
    const fromPrep = demandPrepRecipe.get(String(raw.id)) || 0;
    const fromProducts = demandProductRecipe.get(String(raw.id)) || 0;
    const needRecipeTotal = qty3(fromPrep + fromProducts);
    const needStorage = recipeQtyToStorage(needRecipeTotal, raw);
    const current = qty3(raw.currentQty);
    const min = qty3(raw.minStock);
    const target = qty3(min + needStorage);
    const suggestedBuy = qty3(Math.max(0, target - current));
    const willDeplete =
      suggestedBuy > 0.0005 || current <= min + 0.0005 || (needStorage > 0 && current < needStorage);
    if (!willDeplete && current > min) continue;
    items.push({
      rawMaterialId: raw.id,
      name: raw.name,
      storageUom: raw.storageUom,
      recipeUom: raw.recipeUom,
      currentQty: current,
      minStock: min,
      demandFromPrepRecipe: fromPrep,
      demandFromProductRecipes: fromProducts,
      projectedNeedStorage: needStorage,
      suggestedPurchaseQty: suggestedBuy,
    });
  }
  items.sort((a, b) => b.suggestedPurchaseQty - a.suggestedPurchaseQty);
  return { items, count: items.length };
}

function supplierTotals(bucket, supplierId) {
  let purchases = 0;
  let paid = 0;
  for (const pur of bucket.purchases) {
    if (String(pur.supplierId) !== String(supplierId)) continue;
    purchases = money3(purchases + money3(pur.totalWithTax ?? pur.subtotal ?? 0));
    paid = money3(paid + money3(pur.amountPaid ?? 0));
  }
  return { purchases, paid, remaining: money3(Math.max(0, purchases - paid)) };
}

function upsertRawMaterial(bucket, body) {
  initBucketOps(bucket);
  const name = String(body.name || '').trim();
  if (!name) throw Object.assign(new Error('اسم المادة مطلوب'), { code: 400 });
  const id = String(body.id || '').trim();
  const now = new Date().toISOString();
  const storageUom = String(body.storageUom || body.storage_uom || body.unit || 'kg').trim();
  const recipeUom = String(
    body.recipeUom || body.recipe_uom || body.ingredientUom || storageUom,
  ).trim();
  const storageToRecipeFactor =
    qty3(
      body.storageToRecipeFactor ??
        body.storage_to_recipe_factor ??
        body.conversionFactor ??
        1,
    ) || 1;
  const minStock = qty3(
    body.minStockAlert ?? body.minStock ?? body.min_stock ?? body.minLevel ?? 0,
  );
  const patch = {
    name,
    category: String(body.category || 'خام').trim(),
    itemType: String(body.itemType || 'RAW').trim(),
    unit: storageUom,
    storageUom,
    recipeUom,
    ingredientUom: recipeUom,
    storageToRecipeFactor,
    conversionFactor: storageToRecipeFactor,
    purchasingUnits: Array.isArray(body.purchasingUnits)
      ? body.purchasingUnits
      : undefined,
    unitPresetId: body.unitPresetId ? String(body.unitPresetId) : null,
    currentQty: qty3(body.currentQty ?? body.current_qty),
    unitCost: money3(body.unitCost ?? body.unit_cost ?? body.initialUnitCost ?? 0),
    minStock,
    minStockAlert: minStock,
    updatedAt: now,
  };
  if (id) {
    const idx = bucket.rawMaterials.findIndex((r) => String(r.id) === id);
    if (idx < 0) throw Object.assign(new Error('المادة غير موجودة'), { code: 404 });
    bucket.rawMaterials[idx] = normalizeRaw({ ...bucket.rawMaterials[idx], ...patch, id });
    return bucket.rawMaterials[idx];
  }
  const record = normalizeRaw({ id: randomUUID(), ...patch });
  bucket.rawMaterials.push(record);
  return record;
}

function deleteRawMaterial(bucket, id) {
  initBucketOps(bucket);
  const before = bucket.rawMaterials.length;
  bucket.rawMaterials = bucket.rawMaterials.filter((r) => String(r.id) !== String(id));
  if (bucket.rawMaterials.length === before) {
    throw Object.assign(new Error('المادة غير موجودة'), { code: 404 });
  }
}

function upsertSupplier(bucket, body) {
  initBucketOps(bucket);
  const name = String(body.name || '').trim();
  if (!name) throw Object.assign(new Error('اسم المورد مطلوب'), { code: 400 });
  const id = String(body.id || '').trim();
  const now = new Date().toISOString();
  if (id) {
    const idx = bucket.suppliers.findIndex((s) => String(s.id) === id);
    if (idx < 0) throw Object.assign(new Error('المورد غير موجود'), { code: 404 });
    bucket.suppliers[idx] = normalizeSupplier({
      ...bucket.suppliers[idx],
      name,
      phone: String(body.phone || bucket.suppliers[idx].phone || '').trim(),
      notes: String(body.notes || bucket.suppliers[idx].notes || '').trim(),
      updatedAt: now,
    });
    return bucket.suppliers[idx];
  }
  const record = normalizeSupplier({
    id: randomUUID(),
    name,
    phone: String(body.phone || '').trim(),
    notes: String(body.notes || '').trim(),
    updatedAt: now,
  });
  bucket.suppliers.push(record);
  return record;
}

function deleteSupplier(bucket, supplierId) {
  initBucketOps(bucket);
  bucket.suppliers = bucket.suppliers.filter((s) => String(s.id) !== String(supplierId));
}

function applyWeightedCost(raw, addQty, addUnitCost) {
  const oldQty = qty3(raw.currentQty);
  const oldCost = money3(raw.unitCost);
  const newQty = qty3(oldQty + addQty);
  if (newQty <= 0.0005) {
    raw.currentQty = 0;
    return;
  }
  const totalValue = money3(oldQty * oldCost + addQty * addUnitCost);
  raw.unitCost = money3(totalValue / newQty);
  raw.currentQty = newQty;
  raw.updatedAt = new Date().toISOString();
}

function createPurchase(bucket, body) {
  initBucketOps(bucket);
  const supplierId = String(body.supplierId || body.supplier_id || '').trim();
  const supplier = bucket.suppliers.find((s) => String(s.id) === supplierId);
  if (!supplier) throw Object.assign(new Error('المورد غير موجود'), { code: 400 });
  const rawLines = Array.isArray(body.lines) ? body.lines : [];
  if (!rawLines.length) throw Object.assign(new Error('أضف بنداً واحداً على الأقل'), { code: 400 });
  const lines = [];
  let subtotal = 0;
  for (const row of rawLines) {
    const rawId = String(row.rawMaterialId || row.raw_material_id || '').trim();
    const raw = bucket.rawMaterials.find((r) => String(r.id) === rawId);
    if (!raw) throw Object.assign(new Error('مادة خام غير موجودة'), { code: 400 });
    const { qtyStorage, unitCostStorage } = resolvePurchaseLineToStorage(raw, row);
  if (qtyStorage <= 0) throw Object.assign(new Error('كمية غير صالحة'), { code: 400 });
    const lineTotal = money3(qtyStorage * unitCostStorage);
    subtotal = money3(subtotal + lineTotal);
    lines.push({
      rawMaterialId: rawId,
      name: raw.name,
      qty: qtyStorage,
      unitCost: unitCostStorage,
      lineTotal,
      purchaseUnitId: row.purchaseUnitId || row.purchase_unit_id || null,
    });
    applyWeightedCost(raw, qtyStorage, unitCostStorage);
  }
  const tax = money3(body.taxAmount ?? body.tax_amount ?? 0);
  const totalWithTax = money3(subtotal + tax);
  const paymentMode = String(body.paymentMode || body.payment_mode || 'full').toLowerCase();
  let amountPaid = money3(body.amountPaid ?? body.amount_paid ?? totalWithTax);
  if (paymentMode === 'credit') amountPaid = 0;
  if (paymentMode === 'full') amountPaid = totalWithTax;
  if (amountPaid > totalWithTax) amountPaid = totalWithTax;
  const amountDue = money3(Math.max(0, totalWithTax - amountPaid));
  const now = new Date().toISOString();
  const purchase = {
    id: randomUUID(),
    supplierId,
    supplierName: supplier.name,
    lines,
    subtotal,
    taxAmount: tax,
    totalWithTax,
    paymentMode,
    amountPaid,
    amountDue,
    purchaseDate: body.purchaseDate || body.purchase_date || now.slice(0, 10),
    notes: String(body.notes || '').trim(),
    createdAt: now,
  };
  bucket.purchases.unshift(purchase);
  if (amountPaid > 0.0005) {
    bucket.supplierPayments.unshift({
      id: randomUUID(),
      supplierId,
      purchaseId: purchase.id,
      amount: amountPaid,
      kind: 'initial',
      note: 'دفعة عند تسجيل الفاتورة',
      createdAt: now,
    });
  }
  return purchase;
}

function applySupplierPayment(bucket, supplierId, body) {
  initBucketOps(bucket);
  const supplier = bucket.suppliers.find((s) => String(s.id) === String(supplierId));
  if (!supplier) throw Object.assign(new Error('المورد غير موجود'), { code: 404 });
  const totals = supplierTotals(bucket, supplierId);
  const pay = money3(body.amount ?? body.paymentAmount ?? 0);
  if (pay <= 0.0005) throw Object.assign(new Error('مبلغ الدفعة غير صالح'), { code: 400 });
  if (pay > totals.remaining + 0.0005) {
    throw Object.assign(new Error('المبلغ يتجاوز المتبقي على المورد'), { code: 400 });
  }
  let left = pay;
  for (const pur of bucket.purchases) {
    if (String(pur.supplierId) !== String(supplierId)) continue;
    const due = money3(pur.amountDue ?? 0);
    if (due <= 0.0005) continue;
    const applied = money3(Math.min(due, left));
    pur.amountPaid = money3(money3(pur.amountPaid ?? 0) + applied);
    pur.amountDue = money3(Math.max(0, due - applied));
    left = money3(left - applied);
    if (left <= 0.0005) break;
  }
  const record = {
    id: randomUUID(),
    supplierId,
    amount: pay,
    kind: pay >= totals.remaining - 0.0005 ? 'full' : 'partial',
    note: String(body.note || '').trim(),
    createdAt: new Date().toISOString(),
  };
  bucket.supplierPayments.unshift(record);
  return record;
}

function addOperatingExpense(bucket, body) {
  initBucketOps(bucket);
  const title = String(body.title || '').trim();
  const amount = money3(body.amount);
  const category = String(body.category || body.type || 'other').trim();
  if (!title || amount <= 0) {
    throw Object.assign(new Error('العنوان والمبلغ مطلوبان'), { code: 400 });
  }
  const record = {
    id: randomUUID(),
    title,
    category,
    amount,
    date: body.date || new Date().toISOString().slice(0, 10),
    notes: String(body.notes || '').trim(),
    createdAt: new Date().toISOString(),
  };
  bucket.operatingExpenses.unshift(record);
  return record;
}

function deductForDispatch(bucket, dispatchLines) {
  initBucketOps(bucket);
  const rawById = new Map(bucket.rawMaterials.map((r) => [String(r.id), r]));
  let cogs = 0;
  for (const line of dispatchLines) {
    const product = bucket.products.find((p) => String(p.id) === String(line.productId));
    if (!product) continue;
    const recipe = Array.isArray(product.recipe) ? product.recipe : [];
    for (const row of recipe) {
      const needInput = qty3(qty3(row.qtyPerUnit ?? row.qty_per_unit) * line.quantity);
      const prepId = row.prepItemId || row.prep_item_id;
      if (prepId) {
        const uom = row.consumptionUom || row.consumption_uom || row.uom;
        cogs = money3(cogs + prepLineCost(bucket, prepId, needInput, uom));
        const prepIdx = bucket.prepItems.findIndex((p) => String(p.id) === String(prepId));
        if (prepIdx >= 0) {
          const prep = normalizePrepItem(bucket.prepItems[prepIdx], rawById);
          const needBase = prepQtyToRecipeBase(prep, needInput, uom);
          bucket.prepItems[prepIdx] = {
            ...bucket.prepItems[prepIdx],
            currentQty: qty3(Math.max(0, qty3(prep.currentQty) - needBase)),
            updatedAt: new Date().toISOString(),
          };
        }
        continue;
      }
      const doughId = row.doughBatchId || row.dough_batch_id;
      if (doughId) {
        cogs = money3(cogs + doughLineCost(bucket, doughId, needInput));
        continue;
      }
      const needRecipe = needInput;
      const rawId = String(row.rawMaterialId || row.raw_material_id);
      const raw = rawById.get(rawId);
      if (!raw) continue;
      const needStorage = recipeQtyToStorage(needRecipe, raw);
      const cost = money3(needStorage * money3(raw.unitCost));
      cogs = money3(cogs + cost);
      raw.currentQty = qty3(Math.max(0, qty3(raw.currentQty) - needStorage));
      raw.updatedAt = new Date().toISOString();
    }
  }
  return cogs;
}

function computePnL(bucket, { from, to }) {
  initBucketOps(bucket);
  const fromMs = from ? new Date(from).getTime() : 0;
  const toMs = to ? new Date(to).getTime() : Date.now();
  const inRange = (iso) => {
    const t = new Date(iso || 0).getTime();
    return t >= fromMs && t <= toMs + 86400000;
  };
  let revenue = 0;
  let cogs = 0;
  for (const d of bucket.dispatches) {
    if (!inRange(d.createdAt)) continue;
    revenue = money3(revenue + money3(d.total));
    cogs = money3(cogs + money3(d.cogsTotal ?? d.cogs_total ?? 0));
  }
  let expenses = 0;
  for (const e of bucket.operatingExpenses) {
    if (!inRange(e.date || e.createdAt)) continue;
    expenses = money3(expenses + money3(e.amount));
  }
  let supplierDue = 0;
  for (const s of bucket.suppliers) {
    supplierDue = money3(supplierDue + supplierTotals(bucket, s.id).remaining);
  }
  const net = money3(revenue - cogs - expenses);
  const margin = revenue > 0.0005 ? money3((net / revenue) * 100) : 0;
  return { revenue, cogs, expenses, supplierDue, net, marginPct: margin, from, to };
}

function ensurePrepItemsFromDough(bucket) {
  initBucketOps(bucket);
  for (const b of bucket.doughBatches) {
    const linked = bucket.prepItems.some(
      (p) => String(p.doughBatchId || '') === String(b.id),
    );
    if (!linked) syncPrepItemFromDoughBatch(bucket, b);
  }
}

function opsStateExtras(bucket) {
  initBucketOps(bucket);
  ensurePrepItemsFromDough(bucket);
  const suppliers = bucket.suppliers.map(normalizeSupplier).map((s) => ({
    ...s,
    ...supplierTotals(bucket, s.id),
  }));
  const rawById = new Map(bucket.rawMaterials.map((r) => [String(r.id), normalizeRaw(r)]));
  return {
    rawMaterials: bucket.rawMaterials.map(normalizeRaw),
    suppliers,
    purchases: bucket.purchases.slice(0, 100),
    supplierPayments: bucket.supplierPayments.slice(0, 100),
    operatingExpenses: bucket.operatingExpenses.slice(0, 100),
    stockAlerts: stockAlerts(bucket),
    rawShortagePlan: rawDemandShortages(bucket),
    doughBatches: bucket.doughBatches.map((b) => normalizeDoughBatch(b, rawById)),
    prepItems: bucket.prepItems.map((p) => normalizePrepItem(p, rawById)),
    products: enrichProducts(bucket),
  };
}

function upsertDoughBatch(bucket, body) {
  initBucketOps(bucket);
  const rawById = new Map(bucket.rawMaterials.map((r) => [String(r.id), normalizeRaw(r)]));
  const name = String(body.name || 'عجنة').trim();
  const id = String(body.id || '').trim();
  const now = new Date().toISOString();
  const draft = normalizeDoughBatch(
    {
      id: id || randomUUID(),
      name,
      yieldUom: body.yieldUom || body.yield_uom || 'g',
      lines: body.lines || [],
      totalYieldQty: body.totalYieldQty ?? body.total_yield_qty,
      allocations: body.allocations || [],
      updatedAt: now,
    },
    rawById,
  );
  if (id) {
    const idx = bucket.doughBatches.findIndex((b) => String(b.id) === id);
    if (idx < 0) throw Object.assign(new Error('دفعة العجنة غير موجودة'), { code: 404 });
    bucket.doughBatches[idx] = draft;
    syncPrepItemFromDoughBatch(bucket, bucket.doughBatches[idx]);
    const saved = bucket.doughBatches[idx];
    if (body.produceStock === true || body.produce_stock === true) {
      producePrepBatch(bucket, { doughBatchId: saved.id, batches: body.batches ?? 1 });
    }
    return saved;
  }
  bucket.doughBatches.unshift(draft);
  syncPrepItemFromDoughBatch(bucket, bucket.doughBatches[0]);
  const saved = bucket.doughBatches[0];
  if (body.produceStock === true || body.produce_stock === true) {
    producePrepBatch(bucket, { doughBatchId: saved.id, batches: body.batches ?? 1 });
  }
  return saved;
}

function applyDoughBatchToProducts(bucket, body) {
  initBucketOps(bucket);
  const batchId = String(body.batchId || body.batch_id || '').trim();
  const batch = doughBatchById(bucket, batchId);
  if (!batch) throw Object.assign(new Error('دفعة العجنة غير موجودة'), { code: 404 });
  const allocations = Array.isArray(body.allocations) ? body.allocations : batch.allocations;
  if (!allocations.length) {
    throw Object.assign(new Error('حدد المنتجات وكميات العجين'), { code: 400 });
  }
  const prep = syncPrepItemFromDoughBatch(bucket, batch);
  const replace = body.replaceExisting !== false;
  for (const alloc of allocations) {
    const productId = String(alloc.productId || alloc.product_id || '').trim();
    const qtyPerUnit = qty3(alloc.qtyPerUnit ?? alloc.qty_per_unit ?? 0);
    if (!productId || qtyPerUnit <= 0) continue;
    const product = bucket.products.find((p) => String(p.id) === productId);
    if (!product) continue;
    let recipe = Array.isArray(product.recipe) ? [...product.recipe] : [];
    if (replace) {
      recipe = recipe.filter((line) => {
        if (String(line.doughBatchId || line.dough_batch_id || '') === batchId) return false;
        if (String(line.prepItemId || line.prep_item_id || '') === prep.id) return false;
        return true;
      });
    }
    recipe.push({
      prepItemId: prep.id,
      prepItemName: prep.name,
      qtyPerUnit,
      consumptionUom: 'g',
      componentLabel: `محضّر: ${prep.name}`,
    });
    product.recipe = recipe;
    product.updatedAt = new Date().toISOString();
  }
  const idx = bucket.doughBatches.findIndex((b) => String(b.id) === batchId);
  if (idx >= 0) {
    bucket.doughBatches[idx] = {
      ...bucket.doughBatches[idx],
      allocations: allocations.map((a) => ({
        productId: String(a.productId || a.product_id || ''),
        qtyPerUnit: qty3(a.qtyPerUnit ?? a.qty_per_unit ?? 0),
      })),
      updatedAt: new Date().toISOString(),
    };
  }
  enrichProducts(bucket);
  return batch;
}

function upsertPrepItem(bucket, body) {
  initBucketOps(bucket);
  const rawById = prepRawById(bucket);
  const id = String(body.id || '').trim();
  const name = String(body.name || 'مادة محضّرة').trim();
  const lines = normalizePrepLines(body.lines || [], rawById);
  if (!lines.length) {
    throw Object.assign(new Error('أضف مواد خام لدفعة التحضير'), { code: 400 });
  }
  const totalYieldQty = qty3(body.totalYieldQty ?? body.total_yield_qty ?? 0);
  if (totalYieldQty <= 0) {
    throw Object.assign(new Error('حدد الكمية/الوزن الناتج للدفعة'), { code: 400 });
  }
  const recipeUom = String(body.recipeUom || body.yieldUom || body.yield_uom || 'g').trim();
  const totalCost = money3(lines.reduce((s, l) => money3(s + l.lineCost), 0));
  const idx = id ? bucket.prepItems.findIndex((p) => String(p.id) === id) : -1;
  const prior = idx >= 0 ? bucket.prepItems[idx] : null;
  const draft = normalizePrepItem(
    {
      id: id || randomUUID(),
      name,
      lines,
      totalCost,
      totalYieldQty,
      yieldUom: recipeUom,
      recipeUom,
      doughBatchId: body.doughBatchId || prior?.doughBatchId || null,
      currentQty: prior?.currentQty ?? 0,
      updatedAt: new Date().toISOString(),
    },
    rawById,
  );
  if (idx >= 0) bucket.prepItems[idx] = draft;
  else bucket.prepItems.unshift(draft);
  return draft;
}

function producePrepBatch(bucket, body) {
  initBucketOps(bucket);
  const rawById = prepRawById(bucket);
  let prepId = String(body.prepItemId || body.prep_item_id || '').trim();
  const doughBatchId = String(body.doughBatchId || body.dough_batch_id || '').trim();
  let batches = qty3(body.batches ?? body.batchCount ?? body.batch_count ?? 1);
  if (batches <= 0) {
    throw Object.assign(new Error('عدد الدفعات يجب أن يكون أكبر من صفر'), { code: 400 });
  }
  const saveReference = body.saveReference !== false && body.save_reference !== false;
  if (!prepId && !doughBatchId) {
    throw Object.assign(
      new Error('المادة المحضّرة غير محددة — أعد فتح نافذة التحضير'),
      { code: 400 },
    );
  }
  if (!prepId && doughBatchId) {
    const batch = doughBatchById(bucket, doughBatchId);
    if (!batch) throw Object.assign(new Error('دفعة العجنة غير موجودة'), { code: 404 });
    const synced = syncPrepItemFromDoughBatch(bucket, batch);
    prepId = synced.id;
  }
  const idx = bucket.prepItems.findIndex((p) => String(p.id) === prepId);
  if (idx < 0) throw Object.assign(new Error('المادة المحضّرة غير موجودة'), { code: 404 });
  let prep = normalizePrepItem(bucket.prepItems[idx], rawById);
  let runLines =
    Array.isArray(body.lines) && body.lines.length
      ? normalizePrepLines(body.lines, rawById)
      : prep.lines;
  if (!runLines.length && doughBatchId) {
    const batch = doughBatchById(bucket, doughBatchId);
    if (batch?.lines?.length) {
      runLines = batch.lines;
      prep = normalizePrepItem({ ...bucket.prepItems[idx], lines: batch.lines }, rawById);
    }
  }
  let runYieldPerBatch = prep.totalYieldQty;
  if (body.totalYieldQty != null || body.total_yield_qty != null) {
    runYieldPerBatch = qty3(body.totalYieldQty ?? body.total_yield_qty);
  }
  runLines = runLines.filter(
    (l) => String(l.rawMaterialId || '').trim() && qty3(l.qty) > 0,
  );
  if (!runLines.length) {
    throw Object.assign(
      new Error('أضف مادة خام واحدة على الأقل بكمية أكبر من صفر'),
      { code: 400 },
    );
  }
  if (runYieldPerBatch <= 0) {
    throw Object.assign(
      new Error('حدد الكمية/الوزن الناتج للدفعة (أكبر من صفر)'),
      { code: 400 },
    );
  }
  let batchCost = 0;
  for (const line of runLines) {
    const rawId = String(line.rawMaterialId).trim();
    const raw = rawById.get(rawId);
    if (!raw) {
      throw Object.assign(
        new Error(`مادة خام غير موجودة في المخزن: ${line.name || rawId}`),
        { code: 400 },
      );
    }
    const needRecipe = qty3(qty3(line.qty) * batches);
    if (needRecipe <= 0) continue;
    const needStorage = recipeQtyToStorage(needRecipe, raw);
    if (qty3(raw.currentQty) + 0.0005 < needStorage) {
      throw Object.assign(
        new Error(
          `رصيد غير كافٍ للمادة «${raw.name}»: المطلوب ${needStorage} ${raw.storageUom || raw.unit} · المتاح ${qty3(raw.currentQty)}`,
        ),
        { code: 400 },
      );
    }
    batchCost = money3(batchCost + money3(unitCostPerRecipeUom(raw) * needRecipe));
    raw.currentQty = qty3(raw.currentQty - needStorage);
    raw.updatedAt = new Date().toISOString();
    const rIdx = bucket.rawMaterials.findIndex((r) => String(r.id) === rawId);
    if (rIdx >= 0) bucket.rawMaterials[rIdx] = raw;
  }
  const yieldOut = qty3(runYieldPerBatch * batches);
  const oldQty = qty3(prep.currentQty);
  const oldCost = money3(prep.costPerRecipeUom);
  const newQty = qty3(oldQty + yieldOut);
  const newCostPer =
    newQty > 0.0005 ? money3((oldQty * oldCost + batchCost) / newQty) : money3(prep.costPerRecipeUom);
  const lastProduction = {
    lines: runLines,
    totalYieldQty: runYieldPerBatch,
    batches,
    batchCost,
    yieldOut,
    costPerRecipeUom: runYieldPerBatch > 0 ? money3(batchCost / runYieldPerBatch) : 0,
    createdAt: new Date().toISOString(),
  };
  const perBatchTemplateCost = batches > 0 ? money3(batchCost / batches) : batchCost;
  const base = { ...bucket.prepItems[idx] };
  if (saveReference) {
    base.lines = runLines;
    base.totalYieldQty = runYieldPerBatch;
    base.totalCost = perBatchTemplateCost;
  }
  const updated = normalizePrepItem(
    {
      ...base,
      costPerRecipeUom: newCostPer,
      currentQty: newQty,
      totalCost: saveReference ? perBatchTemplateCost : base.totalCost,
      lastProduction,
      updatedAt: new Date().toISOString(),
    },
    rawById,
  );
  bucket.prepItems[idx] = updated;
  bucket.prepProductions = Array.isArray(bucket.prepProductions) ? bucket.prepProductions : [];
  bucket.prepProductions.unshift({
    id: randomUUID(),
    prepItemId: updated.id,
    batches,
    batchCost,
    yieldOut,
    lines: runLines,
    totalYieldQty: runYieldPerBatch,
    createdAt: lastProduction.createdAt,
  });
  return updated;
}

module.exports = {
  initBucketOps,
  upsertRawMaterial,
  deleteRawMaterial,
  upsertSupplier,
  deleteSupplier,
  createPurchase,
  applySupplierPayment,
  addOperatingExpense,
  deductForDispatch,
  computePnL,
  opsStateExtras,
  enrichProducts,
  recipeCost,
  upsertDoughBatch,
  applyDoughBatchToProducts,
  normalizeDoughBatch,
  upsertPrepItem,
  producePrepBatch,
};