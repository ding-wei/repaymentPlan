import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'DebtApp';

/** 统一错误处理工具 */
export class ErrorHandler {
  /** 记录错误日志并返回用户友好提示 */
  static handle(error: BusinessError, defaultMessage: string = '操作失败，请重试'): string {
    hilog.error(DOMAIN, TAG, 'Error code: %{public}d, message: %{public}s',
      error.code, error.message);
    return defaultMessage;
  }

  /** 静默记录错误（不提示用户） */
  static log(error: BusinessError, context: string = ''): void {
    hilog.error(DOMAIN, TAG, '[%{public}s] Error code: %{public}d, message: %{public}s',
      context, error.code, error.message);
  }
}
