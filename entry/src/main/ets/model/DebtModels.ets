export enum DebtType {
  CREDIT_CARD = 0,
  ONLINE_LOAN = 1,
  OTHER = 2
}

export enum RepayChannel {
  POS_MACHINE = 0,
  BANK_APP = 1,
  ALIPAY_WECHAT = 2,
  AUTO_DEBIT = 3,
  OTHER = 4
}

/** 信用卡 */
export class CreditCard {
  id: number = 0;
  name: string = '';
  creditLimit: number = 0;
  repaymentDay: number = 1;
  createdAt: number = 0;
}

export class DebtItem {
  id: number = 0;
  name: string = '';
  type: DebtType = DebtType.OTHER;
  totalAmount: number = 0;
  remark: string = '';
  createdAt: number = 0;
  repaidAmount: number = 0;
  billingMonth: string = '';
  cardId: number | null = null;

  getRemaining(): number {
    const remaining = this.totalAmount - this.repaidAmount;
    return remaining > 0 ? Math.round(remaining * 100) / 100 : 0;
  }
}

export class RepaymentItem {
  id: number = 0;
  debtId: number = 0;
  amount: number = 0;
  channel: RepayChannel = RepayChannel.OTHER;
  fee: number = 0;
  repayDate: string = '';
  remark: string = '';
  createdAt: number = 0;
  creditedAmount: number = 0;
  cardId: number | null = null;
}

/** 指定账单月份的利息（手续费）合计 */
export class MonthFee {
  month: string = '';
  fee: number = 0;
}

export function toDebtType(raw: number): DebtType {
  if (raw === DebtType.CREDIT_CARD) {
    return DebtType.CREDIT_CARD;
  }
  if (raw === DebtType.ONLINE_LOAN) {
    return DebtType.ONLINE_LOAN;
  }
  return DebtType.OTHER;
}

export function toRepayChannel(raw: number): RepayChannel {
  if (raw === RepayChannel.POS_MACHINE) {
    return RepayChannel.POS_MACHINE;
  }
  if (raw === RepayChannel.BANK_APP) {
    return RepayChannel.BANK_APP;
  }
  if (raw === RepayChannel.ALIPAY_WECHAT) {
    return RepayChannel.ALIPAY_WECHAT;
  }
  if (raw === RepayChannel.AUTO_DEBIT) {
    return RepayChannel.AUTO_DEBIT;
  }
  return RepayChannel.OTHER;
}

export function debtTypeName(type: DebtType): string {
  if (type === DebtType.CREDIT_CARD) {
    return '信用卡';
  }
  if (type === DebtType.ONLINE_LOAN) {
    return '网贷平台';
  }
  return '其他欠款';
}

export function repayChannelName(channel: RepayChannel): string {
  if (channel === RepayChannel.POS_MACHINE) {
    return '刷卡机';
  }
  if (channel === RepayChannel.BANK_APP) {
    return '银行APP';
  }
  if (channel === RepayChannel.ALIPAY_WECHAT) {
    return '支付宝/微信';
  }
  if (channel === RepayChannel.AUTO_DEBIT) {
    return '自动扣款';
  }
  return '其他渠道';
}

export function formatAmount(amount: number): string {
  return amount.toFixed(2);
}

export function formatPercent(repaid: number, total: number): number {
  if (total <= 0) {
    return 0;
  }
  const percent = repaid / total * 100;
  if (percent > 100) {
    return 100;
  }
  return Math.round(percent);
}

export function currentMonth(): string {
  const now = new Date();
  const year = now.getFullYear();
  const month = now.getMonth() + 1;
  return `${year}-${month < 10 ? '0' + month : month}`;
}

export function nextMonth(): string {
  const now = new Date();
  const year = now.getFullYear();
  const month = now.getMonth() + 1;
  if (month === 12) {
    return `${year + 1}-01`;
  }
  const m = month + 1;
  return `${year}-${m < 10 ? '0' + m : m}`;
}

/** 指定月份的上一个月（YYYY-MM），如 2026-01 → 2025-12 */
export function prevMonthOf(month: string): string {
  const parts = month.split('-');
  if (parts.length !== 2) {
    return month;
  }
  const year = Number.parseInt(parts[0], 10);
  const m = Number.parseInt(parts[1], 10);
  if (Number.isNaN(year) || Number.isNaN(m)) {
    return month;
  }
  if (m === 1) {
    return `${year - 1}-12`;
  }
  const p = m - 1;
  return `${year}-${p < 10 ? '0' + p : p}`;
}

export function monthLabel(month: string): string {
  if (month === '') {
    return '';
  }
  const parts = month.split('-');
  if (parts.length !== 2) {
    return month;
  }
  return `${parts[0]}年${parts[1]}月`;
}
