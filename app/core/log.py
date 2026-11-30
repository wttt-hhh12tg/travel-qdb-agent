import sys
from pathlib import Path

from loguru import logger

from app.conf.app_config import app_config


def setup_logger():
    """初始化日志，支持文件与控制台双输出"""
    # 移除默认 handler
    logger.remove()

    # 控制台输出
    if app_config.logging.console.enable:
        logger.add(
            sys.stderr,
            level=app_config.logging.console.level,
            format="<green>{time:YYYY-MM-DD HH:mm:ss}</green> | "
                   "<level>{level: <8}</level> | "
                   "<cyan>{name}</cyan>:<cyan>{function}</cyan>:<cyan>{line}</cyan> - "
                   "<level>{message}</level>",
        )

    # 文件输出
    if app_config.logging.file.enable:
        log_dir = Path(__file__).parents[2] / app_config.logging.file.path
        log_dir.mkdir(parents=True, exist_ok=True)
        logger.add(
            log_dir / "app.log",
            level=app_config.logging.file.level,
            rotation=app_config.logging.file.rotation,
            retention=app_config.logging.file.retention,
            encoding="utf-8",
            enqueue=True,  # 异步写日志，避免阻塞业务，也降低多进程/Windows 文件锁冲突
            format="{time:YYYY-MM-DD HH:mm:ss} | {level: <8} | "
                   "{name}:{function}:{line} - {message}",
        )

    return logger


# 初始化日志
logger = setup_logger()
