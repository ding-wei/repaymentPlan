import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  DebtItem, DebtType, RepaymentItem, RepayChannel,
  CreditCard, MonthFee, toDebtType, toRepayChannel
} from '../model/DebtModels';

const DOMAIN = 0x0001;
const TAG = 'DebtDb';

export class DebtDb {
  private static instance: DebtDb | null = null;
  private store: relationalStore.RdbStore | null = null;

  static getInstance(): DebtDb {
    if (DebtDb.instance === null) {
      DebtDb.instance = new DebtDb();
    }
    return DebtDb.instance;
  }

  async init(context: Context): Promise<void> {
    if (this.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'repayment_plan.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    this.store = await relationalStore.getRdbStore(context, config);
    await this.createTables();
  }

  /** 获取已初始化的 store，未初始化时抛异常 */
  private getStore(): relationalStore.RdbStore {
    if (this.store === null) {
      throw new Error('Database not initialized');
    }
    return this.store;
  }

  // ─────── ResultSet 映射工具方法 ───────

  private mapCreditCard(resultSet: relationalStore.ResultSet): CreditCard {
    const item = new CreditCard();
    item.id = resultSet.getLong(resultSet.getColumnIndex('id'));
    item.name = resultSet.getString(resultSet.getColumnIndex('name'));
    item.creditLimit = resultSet.getDouble(resultSet.getColumnIndex('credit_limit'));
    item.repaymentDay = resultSet.getLong(resultSet.getColumnIndex('repayment_day'));
    item.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
    return item;
  }

  private mapDebtItem(resultSet: relationalStore.ResultSet): DebtItem {
    const item = new DebtItem();
    item.id = resultSet.getLong(resultSet.getColumnIndex('id'));
    item.name = resultSet.getString(resultSet.getColumnIndex('name'));
    item.type = toDebtType(resultSet.getLong(resultSet.getColumnIndex('type')));
    item.totalAmount = resultSet.getDouble(resultSet.getColumnIndex('total_amount'));
    item.remark = resultSet.getString(resultSet.getColumnIndex('remark'));
    item.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
    item.repaidAmount = resultSet.getDouble(resultSet.getColumnIndex('repaid'));
    item.billingMonth = resultSet.getString(resultSet.getColumnIndex('billing_month'));
    const ci = resultSet.getColumnIndex('card_id');
    if (!resultSet.isColumnNull(ci)) {
      item.cardId = resultSet.getLong(ci);
    }
    return item;
  }

  private mapRepaymentItem(resultSet: relationalStore.ResultSet): RepaymentItem {
    const item = new RepaymentItem();
    item.id = resultSet.getLong(resultSet.getColumnIndex('id'));
    item.debtId = resultSet.getLong(resultSet.getColumnIndex('debt_id'));
    item.amount = resultSet.getDouble(resultSet.getColumnIndex('amount'));
    item.channel = toRepayChannel(resultSet.getLong(resultSet.getColumnIndex('channel')));
    item.fee = resultSet.getDouble(resultSet.getColumnIndex('fee'));
    item.repayDate = resultSet.getString(resultSet.getColumnIndex('repay_date'));
    item.remark = resultSet.getString(resultSet.getColumnIndex('remark'));
    item.createdAt = resultSet.getLong(resultSet.getColumnIndex('created_at'));
    item.creditedAmount = resultSet.getDouble(resultSet.getColumnIndex('credited_amount'));
    const ci = resultSet.getColumnIndex('card_id');
    if (!resultSet.isColumnNull(ci)) {
      item.cardId = resultSet.getLong(ci);
    }
    return item;
  }

  // ─────── 建表 ───────

  private async createTables(): Promise<void> {
    const store = this.getStore();
    await store.executeSql(`CREATE TABLE IF NOT EXISTS debt (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type INTEGER NOT NULL DEFAULT 2,
      total_amount REAL NOT NULL,
      remark TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL,
      billing_month TEXT NOT NULL DEFAULT '',
      card_id INTEGER DEFAULT NULL
    )`);
    await store.executeSql(`CREATE TABLE IF NOT EXISTS repayment (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      debt_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      channel INTEGER NOT NULL DEFAULT 4,
      fee REAL NOT NULL DEFAULT 0,
      repay_date TEXT NOT NULL,
      remark TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL,
      credited_amount REAL NOT NULL DEFAULT 0,
      card_id INTEGER DEFAULT NULL,
      FOREIGN KEY (debt_id) REFERENCES debt (id) ON DELETE CASCADE
    )`);
    await store.executeSql(`CREATE TABLE IF NOT EXISTS credit_card (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      credit_limit REAL NOT NULL DEFAULT 0,
      repayment_day INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    )`);

    // 数据库索引（加速频繁查询）
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_debt_month ON debt(billing_month)');
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_debt_card ON debt(card_id)');
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_repayment_debt ON repayment(debt_id)');
    await store.executeSql('CREATE INDEX IF NOT EXISTS idx_repayment_date ON repayment(repay_date)');

    // 兼容旧表：添加可能缺失的列
    try {
      await store.executeSql(`ALTER TABLE debt ADD COLUMN billing_month TEXT NOT NULL DEFAULT ''`);
    } catch (_e) { }
    try {
      await store.executeSql(`ALTER TABLE debt ADD COLUMN card_id INTEGER DEFAULT NULL`);
    } catch (_e) { }
    try {
      await store.executeSql(`ALTER TABLE repayment ADD COLUMN credited_amount REAL NOT NULL DEFAULT 0`);
    } catch (_e) { }
    try {
      await store.executeSql(`ALTER TABLE repayment ADD COLUMN card_id INTEGER DEFAULT NULL`);
    } catch (_e) { }
  }

  // ─────── 信用卡 CRUD ───────

  async listCreditCards(): Promise<CreditCard[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT id, name, credit_limit, repayment_day, created_at
         FROM credit_card ORDER BY created_at ASC`);
      const cards: CreditCard[] = [];
      while (resultSet.goToNextRow()) {
        cards.push(this.mapCreditCard(resultSet));
      }
      resultSet.close();
      return cards;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'listCreditCards failed: %{public}s', (e as Error).message);
      return [];
    }
  }

  async insertCreditCard(name: string, creditLimit: number, repaymentDay: number): Promise<number> {
    try {
      const store = this.getStore();
      const bucket: relationalStore.ValuesBucket = {
        'name': name,
        'credit_limit': creditLimit,
        'repayment_day': repaymentDay,
        'created_at': Date.now()
      };
      return await store.insert('credit_card', bucket);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'insertCreditCard failed: %{public}s', (e as Error).message);
      return -1;
    }
  }

  async updateCreditCard(id: number, name: string, creditLimit: number, repaymentDay: number): Promise<void> {
    try {
      const store = this.getStore();
      const bucket: relationalStore.ValuesBucket = {
        'name': name,
        'credit_limit': creditLimit,
        'repayment_day': repaymentDay
      };
      const predicate = new relationalStore.RdbPredicates('credit_card');
      predicate.equalTo('id', id);
      await store.update(bucket, predicate);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'updateCreditCard failed: %{public}s', (e as Error).message);
    }
  }

  // 查询平台关联的负债笔数；查询失败返回 -1（调用方应阻止删除）
  async countDebtsByCard(cardId: number): Promise<number> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        'SELECT COUNT(*) AS cnt FROM debt WHERE card_id = ?', [cardId]);
      let count = 0;
      if (resultSet.goToNextRow()) {
        count = resultSet.getLong(resultSet.getColumnIndex('cnt'));
      }
      resultSet.close();
      return count;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'countDebtsByCard failed: %{public}s', (e as Error).message);
      return -1;
    }
  }

  async deleteCreditCard(id: number): Promise<void> {
    try {
      const store = this.getStore();
      const predicate = new relationalStore.RdbPredicates('credit_card');
      predicate.equalTo('id', id);
      await store.delete(predicate);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'deleteCreditCard failed: %{public}s', (e as Error).message);
    }
  }

  // ─────── 负债 CRUD ───────

  async insertDebt(name: string, type: DebtType, totalAmount: number, remark: string,
    billingMonth: string, cardId?: number | null): Promise<number> {
    try {
      const store = this.getStore();
      const bucket: relationalStore.ValuesBucket = {
        'name': name,
        'type': type,
        'total_amount': totalAmount,
        'remark': remark,
        'created_at': Date.now(),
        'billing_month': billingMonth
      };
      if (cardId !== undefined && cardId !== null) {
        bucket['card_id'] = cardId;
      }
      return await store.insert('debt', bucket);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'insertDebt failed: %{public}s', (e as Error).message);
      return -1;
    }
  }

  async updateDebt(id: number, totalAmount: number, name: string, remark: string,
    billingMonth: string, cardId?: number | null): Promise<void> {
    try {
      const store = this.getStore();
      const bucket: relationalStore.ValuesBucket = {
        'total_amount': totalAmount,
        'name': name,
        'remark': remark,
        'billing_month': billingMonth
      };
      if (cardId !== undefined) {
        if (cardId !== null) {
          bucket['card_id'] = cardId;
        } else {
          bucket['card_id'] = null;
        }
      }
      const predicate = new relationalStore.RdbPredicates('debt');
      predicate.equalTo('id', id);
      await store.update(bucket, predicate);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'updateDebt failed: %{public}s', (e as Error).message);
    }
  }

  async deleteDebt(debtId: number): Promise<void> {
    try {
      const store = this.getStore();
      const repayPredicate = new relationalStore.RdbPredicates('repayment');
      repayPredicate.equalTo('debt_id', debtId);
      await store.delete(repayPredicate);
      const debtPredicate = new relationalStore.RdbPredicates('debt');
      debtPredicate.equalTo('id', debtId);
      await store.delete(debtPredicate);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'deleteDebt failed: %{public}s', (e as Error).message);
    }
  }

  /** 删除某账单月的全部数据（该月所有负债及其还款记录），成功返回 true */
  async deleteMonthData(month: string): Promise<boolean> {
    try {
      const store = this.getStore();
      await store.executeSql(
        `DELETE FROM repayment WHERE debt_id IN (SELECT id FROM debt WHERE billing_month = ?)`, [month]);
      await store.executeSql(`DELETE FROM debt WHERE billing_month = ?`, [month]);
      return true;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'deleteMonthData failed: %{public}s', (e as Error).message);
      return false;
    }
  }

  async listDebts(): Promise<DebtItem[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT d.id, d.name, d.type, d.total_amount, d.remark, d.created_at, d.billing_month,
         d.card_id,
         IFNULL((SELECT SUM(CASE WHEN r.channel = 0 THEN r.credited_amount ELSE r.amount END)
                 FROM repayment r WHERE r.debt_id = d.id), 0) AS repaid
         FROM debt d ORDER BY d.billing_month DESC, d.created_at ASC`);
      const debts: DebtItem[] = [];
      while (resultSet.goToNextRow()) {
        debts.push(this.mapDebtItem(resultSet));
      }
      resultSet.close();
      return debts;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'listDebts failed: %{public}s', (e as Error).message);
      return [];
    }
  }

  async getDebt(debtId: number): Promise<DebtItem | null> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT d.id, d.name, d.type, d.total_amount, d.remark, d.created_at, d.billing_month,
         d.card_id,
         IFNULL((SELECT SUM(CASE WHEN r.channel = 0 THEN r.credited_amount ELSE r.amount END)
                 FROM repayment r WHERE r.debt_id = d.id), 0) AS repaid
         FROM debt d WHERE d.id = ?`, [debtId]);
      let result: DebtItem | null = null;
      if (resultSet.goToNextRow()) {
        result = this.mapDebtItem(resultSet);
      }
      resultSet.close();
      return result;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getDebt failed: %{public}s', (e as Error).message);
      return null;
    }
  }

  async getDebtsByMonth(month: string): Promise<DebtItem[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT d.id, d.name, d.type, d.total_amount, d.remark, d.created_at, d.billing_month,
         d.card_id,
         IFNULL((SELECT SUM(CASE WHEN r.channel = 0 THEN r.credited_amount ELSE r.amount END)
                 FROM repayment r WHERE r.debt_id = d.id), 0) AS repaid
         FROM debt d WHERE d.billing_month = ? ORDER BY d.created_at ASC`, [month]);
      const debts: DebtItem[] = [];
      while (resultSet.goToNextRow()) {
        debts.push(this.mapDebtItem(resultSet));
      }
      resultSet.close();
      return debts;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getDebtsByMonth failed: %{public}s', (e as Error).message);
      return [];
    }
  }

  /** 所有有负债记录的账单月份（去重、降序） */
  async getMonthsWithDebts(): Promise<string[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT DISTINCT billing_month FROM debt
         WHERE billing_month IS NOT NULL AND billing_month != '' ORDER BY billing_month DESC`);
      const months: string[] = [];
      while (resultSet.goToNextRow()) {
        months.push(resultSet.getString(resultSet.getColumnIndex('billing_month')));
      }
      resultSet.close();
      return months;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getMonthsWithDebts failed: %{public}s', (e as Error).message);
      return [];
    }
  }

  async addDebtAmount(debtId: number, extraAmount: number, platform?: string): Promise<void> {
    try {
      const store = this.getStore();
      if (platform !== undefined && platform.trim().length > 0) {
        await store.executeSql(
          `UPDATE debt SET total_amount = total_amount + ?,
           remark = CASE WHEN remark IS NULL OR remark = '' THEN ? ELSE remark || '；' || ? END
           WHERE id = ?`,
          [extraAmount, platform, platform, debtId]);
      } else {
        await store.executeSql(
          `UPDATE debt SET total_amount = total_amount + ? WHERE id = ?`, [extraAmount, debtId]);
      }
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'addDebtAmount failed: %{public}s', (e as Error).message);
    }
  }

  // ─────── 还款 CRUD ───────

  async insertRepayment(item: RepaymentItem): Promise<number> {
    try {
      const store = this.getStore();
      const bucket: relationalStore.ValuesBucket = {
        'debt_id': item.debtId,
        'amount': item.amount,
        'channel': item.channel,
        'fee': item.fee,
        'repay_date': item.repayDate,
        'remark': item.remark,
        'created_at': Date.now(),
        'credited_amount': item.creditedAmount
      };
      if (item.cardId !== null && item.cardId !== undefined) {
        bucket['card_id'] = item.cardId;
      }
      return await store.insert('repayment', bucket);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'insertRepayment failed: %{public}s', (e as Error).message);
      return -1;
    }
  }

  async deleteRepayment(repaymentId: number): Promise<void> {
    try {
      const store = this.getStore();
      const predicate = new relationalStore.RdbPredicates('repayment');
      predicate.equalTo('id', repaymentId);
      await store.delete(predicate);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'deleteRepayment failed: %{public}s', (e as Error).message);
    }
  }

  async listRepayments(debtId: number): Promise<RepaymentItem[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT id, debt_id, amount, channel, fee, repay_date, remark, created_at, credited_amount, card_id
         FROM repayment WHERE debt_id = ? ORDER BY created_at DESC, id DESC`, [debtId]);
      const items: RepaymentItem[] = [];
      while (resultSet.goToNextRow()) {
        items.push(this.mapRepaymentItem(resultSet));
      }
      resultSet.close();
      return items;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'listRepayments failed: %{public}s', (e as Error).message);
      return [];
    }
  }

  // ─────── 统计 ───────

  /** 指定账单月份所有负债的还款手续费（利息）合计 */
  async getMonthFee(billingMonth: string): Promise<number> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT IFNULL(SUM(r.fee), 0) AS total_fee FROM repayment r
         INNER JOIN debt d ON r.debt_id = d.id WHERE d.billing_month = ?`, [billingMonth]);
      let total = 0;
      if (resultSet.goToFirstRow()) {
        total = resultSet.getDouble(resultSet.getColumnIndex('total_fee'));
      }
      resultSet.close();
      return total;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getMonthFee failed: %{public}s', (e as Error).message);
      return 0;
    }
  }

  async getTotalFee(): Promise<number> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT IFNULL(SUM(fee), 0) AS total_fee FROM repayment`);
      let total = 0;
      if (resultSet.goToFirstRow()) {
        total = resultSet.getDouble(resultSet.getColumnIndex('total_fee'));
      }
      resultSet.close();
      return total;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'getTotalFee failed: %{public}s', (e as Error).message);
      return 0;
    }
  }

  /** 每个账单月份的利息（手续费）合计，按月份升序 */
  async listMonthFees(): Promise<MonthFee[]> {
    try {
      const store = this.getStore();
      const resultSet = await store.querySql(
        `SELECT d.billing_month AS m, IFNULL(SUM(r.fee), 0) AS total_fee
         FROM repayment r INNER JOIN debt d ON r.debt_id = d.id
         WHERE d.billing_month != '' GROUP BY d.billing_month ORDER BY d.billing_month ASC`);
      const list: MonthFee[] = [];
      while (resultSet.goToNextRow()) {
        const item = new MonthFee();
        item.month = resultSet.getString(resultSet.getColumnIndex('m'));
        item.fee = resultSet.getDouble(resultSet.getColumnIndex('total_fee'));
        list.push(item);
      }
      resultSet.close();
      return list;
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'listMonthFees failed: %{public}s', (e as Error).message);
      return [];
    }
  }
}
