/** 数据验证工具 */
export class Validators {
  /** 验证金额：非负、有限数、不超过最大值 */
  static isValidAmount(value: number, max: number = 99999999): boolean {
    return !isNaN(value) && isFinite(value) && value >= 0 && value <= max;
  }

  /** 从字符串解析金额，无效则返回 null */
  static parseAmount(text: string): number | null {
    const trimmed = text.trim();
    if (trimmed === '') {
      return null;
    }
    const value = parseFloat(trimmed);
    if (!Validators.isValidAmount(value)) {
      return null;
    }
    return Math.round(value * 100) / 100;
  }

  /** 验证月份格式 YYYY-MM */
  static isValidMonth(month: string): boolean {
    if (month === '') {
      return false;
    }
    const parts = month.split('-');
    if (parts.length !== 2) {
      return false;
    }
    const year = parseInt(parts[0], 10);
    const m = parseInt(parts[1], 10);
    return year >= 2000 && year <= 2100 && m >= 1 && m <= 12;
  }

  /** 验证非空字符串 */
  static isNonEmpty(text: string): boolean {
    return text.trim().length > 0;
  }

  /** 验证还款日（1-31） */
  static isValidDay(day: number): boolean {
    return day >= 1 && day <= 31;
  }
}
