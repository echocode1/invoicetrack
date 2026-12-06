import { Controller, Get, Injectable, Module, ServiceUnavailableException } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { SkipThrottle } from '@nestjs/throttler';
import type { DbHealthStatus, HealthStatus } from '@invoicetrack/types';
import { PrismaService } from '../prisma/prisma.module';

@Injectable()
export class HealthService {
  constructor(private readonly prisma: PrismaService) {}

  check(): HealthStatus {
    return {
      message: 'This is my service',
      status: 'ok',
      timestamp: new Date().toISOString(),
    };
  }

  async checkDb(): Promise<DbHealthStatus> {
    const started = Date.now();
    try {
      await this.prisma.$queryRaw`SELECT 1`;
    } catch {
      throw new ServiceUnavailableException('Database unreachable');
    }
    return { status: 'ok', database: 'connected', latencyMs: Date.now() - started };
  }
}

@ApiTags('health')
@Controller('health')
export class HealthController {
  constructor(private readonly health: HealthService) {}

  // Keep-alive pings go here, it never touches the database
  @SkipThrottle()
  @Get()
  check() {
    return this.health.check();
  }

  @Get('db')
  checkDb() {
    return this.health.checkDb();
  }
}

@Module({ controllers: [HealthController], providers: [HealthService] })
export class HealthModule {}
