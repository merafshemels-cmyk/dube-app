import { normalizePhone } from './phone';
import { supabase } from './supabase';

export type Shop = { id: string; shop_name: string };

export type Sale = {
  id: string;
  shop_id: string;
  customer_id?: string | null;
  customer_name: string;
  customer_phone: string;
  product_name: string;
  quantity: number;
  unit_price: number;
  total_price: number;
  payment_status: string;
  due_date?: string | null;
  notes?: string | null;
  created_at: string;
  sync_status?: string | null;
};

export type Payment = {
  id: string;
  shop_id: string;
  customer_id?: string | null;
  customer_name: string;
  customer_phone: string;
  amount: number;
  payment_method: string;
  notes?: string | null;
  reference?: string | null;
  created_at: string;
  sync_status?: string | null;
};

export type Customer = {
  key: string;
  name: string;
  phone: string;
  sales: Sale[];
  payments: Payment[];
  totalSales: number;
  totalPaid: number;
  balance: number;
};

export type Ledger = { sales: Sale[]; payments: Payment[] };

export type CreditInput = {
  customerName: string;
  customerPhone: string;
  product: string;
  quantity: number;
  unitPrice: number;
  dueDate?: string | null;
  notes?: string | null;
};

export type PaymentInput = {
  customerName: string;
  customerPhone: string;
  amount: number;
  paymentMethod: string;
  notes?: string | null;
};

export type AppNotification = {
  id: string;
  user_id: string;
  shop_name?: string | null;
  title?: string | null;
  body?: string | null;
  amount?: number | null;
  type?: string | null;
  read: boolean;
  created_at: string;
};

export async function fetchShop(ownerId: string): Promise<Shop> {
  const { data, error } = await supabase
    .from('shops')
    .select('id, shop_name')
    .eq('owner_id', ownerId)
    .order('created_at', { ascending: true })
    .limit(1)
    .maybeSingle();
  if (error) throw error;
  if (data) return data as Shop;

  // Every account gets a shop on first use, so the dashboard never dead-ends
  // on a "no shop" screen. The RPC is idempotent and safe to call repeatedly.
  const ensured = await supabase.rpc('ensure_shop');
  if (ensured.error) throw ensured.error;
  const created = Array.isArray(ensured.data) ? ensured.data[0] : ensured.data;
  if (!created) throw new Error('SHOP_SETUP_FAILED');
  return { id: created.id, shop_name: created.shop_name } as Shop;
}

export async function fetchLedger(shopId: string): Promise<Ledger> {
  const [salesResult, paymentsResult] = await Promise.all([
    supabase
      .from('transactions')
      .select('*')
      .eq('shop_id', shopId)
      .order('created_at', { ascending: false }),
    supabase
      .from('payments')
      .select('*')
      .eq('shop_id', shopId)
      .order('created_at', { ascending: false }),
  ]);
  if (salesResult.error) throw salesResult.error;
  if (paymentsResult.error) throw paymentsResult.error;
  return {
    sales: (salesResult.data ?? []) as Sale[],
    payments: (paymentsResult.data ?? []) as Payment[],
  };
}

export function groupCustomers(ledger: Ledger): Customer[] {
  const rows = new Map<string, Customer>();
  const ensure = (name: string, phone: string) => {
    const normalized = normalizePhone(phone);
    const key = normalized ? `phone:${normalized}` : `name:${name.trim().toLowerCase()}`;
    let row = rows.get(key);
    if (!row) {
      row = {
        key,
        name: name.trim() || '—',
        phone: phone.trim(),
        sales: [],
        payments: [],
        totalSales: 0,
        totalPaid: 0,
        balance: 0,
      };
      rows.set(key, row);
    }
    if (!row.phone && phone) row.phone = phone;
    if (row.name === '—' && name) row.name = name;
    return row;
  };

  for (const sale of ledger.sales) {
    const row = ensure(sale.customer_name || '', sale.customer_phone || '');
    row.sales.push(sale);
    row.totalSales += Number(sale.total_price || 0);
  }
  for (const payment of ledger.payments) {
    const row = ensure(payment.customer_name || '', payment.customer_phone || '');
    row.payments.push(payment);
    row.totalPaid += Number(payment.amount || 0);
  }

  return [...rows.values()]
    .map((row) => ({ ...row, balance: Math.max(0, row.totalSales - row.totalPaid) }))
    .sort((a, b) => a.name.localeCompare(b.name));
}

export function computeMetrics(ledger: Ledger, customers: Customer[]) {
  const start = new Date();
  start.setHours(0, 0, 0, 0);
  const end = new Date(start);
  end.setDate(end.getDate() + 1);
  const sum = (items: Array<{ created_at: string; amount?: number; total_price?: number }>) =>
    items.reduce(
      (total, item) => total + Number(item.amount ?? item.total_price ?? 0),
      0,
    );
  const todaySales = ledger.sales.filter((sale) => {
    const date = new Date(sale.created_at);
    return date >= start && date < end;
  });
  const todayPayments = ledger.payments.filter((payment) => {
    const date = new Date(payment.created_at);
    return date >= start && date < end;
  });
  const creditTotal = sum(ledger.sales);
  const paymentTotal = sum(ledger.payments);
  return {
    todayCredit: sum(todaySales),
    todayPayments: sum(todayPayments),
    outstanding: Math.max(0, creditTotal - paymentTotal),
    customersOwing: customers.filter((customer) => customer.balance > 0).length,
    pendingCount:
      ledger.sales.filter((sale) => sale.sync_status === 'pending_sync').length +
      ledger.payments.filter((payment) => payment.sync_status === 'pending_sync').length,
  };
}

export async function recordCredit(shopId: string, input: CreditInput) {
  const { error } = await supabase.from('transactions').insert({
    shop_id: shopId,
    customer_name: input.customerName.trim(),
    customer_phone: input.customerPhone.trim(),
    product_name: input.product.trim(),
    quantity: input.quantity,
    unit_price: input.unitPrice,
    total_price: input.quantity * input.unitPrice,
    due_date: input.dueDate || null,
    notes: input.notes?.trim() || null,
    payment_status: 'unpaid',
  });
  if (error) throw error;
}

export async function recordPayment(shopId: string, input: PaymentInput): Promise<Payment | null> {
  const { data, error } = await supabase
    .from('payments')
    .insert({
      shop_id: shopId,
      customer_name: input.customerName.trim(),
      customer_phone: input.customerPhone.trim(),
      amount: input.amount,
      payment_method: input.paymentMethod,
      notes: input.notes?.trim() || null,
    })
    .select('*');
  if (error) throw error;
  const rows = (data ?? []) as Payment[];
  return rows[0] ?? null;
}

export async function updateSale(id: string, patch: Partial<Sale>) {
  const { error } = await supabase
    .from('transactions')
    .update({
      product_name: patch.product_name,
      quantity: patch.quantity,
      unit_price: patch.unit_price,
      total_price:
        patch.quantity !== undefined && patch.unit_price !== undefined
          ? patch.quantity * patch.unit_price
          : patch.total_price,
      due_date: patch.due_date,
      notes: patch.notes,
    })
    .eq('id', id);
  if (error) throw error;
}

export async function setSalePaid(id: string, paid: boolean) {
  const { error } = await supabase
    .from('transactions')
    .update({
      payment_status: paid ? 'paid' : 'unpaid',
      paid_at: paid ? new Date().toISOString() : null,
    })
    .eq('id', id);
  if (error) throw error;
}

export async function deleteSale(id: string) {
  const { error } = await supabase.from('transactions').delete().eq('id', id);
  if (error) throw error;
}

export async function deleteCustomerRecords(customer: Customer) {
  const saleIds = customer.sales.map((sale) => sale.id);
  const paymentIds = customer.payments.map((payment) => payment.id);
  if (saleIds.length) {
    const { error } = await supabase.from('transactions').delete().in('id', saleIds);
    if (error) throw error;
  }
  if (paymentIds.length) {
    const { error } = await supabase.from('payments').delete().in('id', paymentIds);
    if (error) throw error;
  }
}

export async function fetchNotifications(userId: string): Promise<AppNotification[]> {
  const { data, error } = await supabase
    .from('notifications')
    .select('*')
    .eq('user_id', userId)
    .order('created_at', { ascending: false })
    .limit(100);
  if (error) throw error;
  return (data ?? []) as AppNotification[];
}

export async function markNotificationRead(id: string) {
  const { error } = await supabase.from('notifications').update({ read: true }).eq('id', id);
  if (error) throw error;
}

export async function markAllNotificationsRead(userId: string) {
  const { error } = await supabase
    .from('notifications')
    .update({ read: true })
    .eq('user_id', userId)
    .eq('read', false);
  if (error) throw error;
}
