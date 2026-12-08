import {
  Body,
  ConflictException,
  Controller,
  Delete,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Transform, Type } from 'class-transformer';
import {
  IsEmail,
  IsInt,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateIf,
} from 'class-validator';
import type { Client as ClientRow } from '@prisma/client';
import type { Client, ClientInput, ClientWithBalance, PaginatedResult } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.module';

const blankToNull = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() || null : value;

export class ClientDto implements ClientInput {
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  @IsString()
  @MinLength(1)
  @MaxLength(120)
  name!: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsEmail()
  @MaxLength(254)
  email?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(40)
  phone?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(300)
  address?: string;
  @IsOptional()
  @Transform(blankToNull)
  @ValidateIf((_, v) => v != null)
  @IsString()
  @MaxLength(1000)
  notes?: string;
}

export class ListClientsQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize = 20;
  @IsOptional() @IsString() @MaxLength(80) search?: string;
}

export function toClient(row: ClientRow): Client {
  return {
    id: row.id,
    name: row.name,
    email: row.email,
    phone: row.phone,
    address: row.address,
    notes: row.notes,
    createdAt: row.createdAt.toISOString(),
  };
}

@Injectable()
export class ClientsService {
  constructor(private readonly prisma: PrismaService) {}

  async list(userId: string, query: ListClientsQuery): Promise<PaginatedResult<ClientWithBalance>> {
    const where = {
      userId,
      ...(query.search
        ? {
            OR: [
              { name: { contains: query.search, mode: 'insensitive' as const } },
              { email: { contains: query.search, mode: 'insensitive' as const } },
            ],
          }
        : {}),
    };
    const [rows, total] = await Promise.all([
      this.prisma.client.findMany({
        where,
        orderBy: { name: 'asc' },
        skip: (query.page - 1) * query.pageSize,
        take: query.pageSize,
        include: { invoices: { select: { amount: true, amountPaid: true, status: true } } },
      }),
      this.prisma.client.count({ where }),
    ]);
    return {
      items: rows.map(({ invoices, ...row }) => this.withBalance(row, invoices)),
      total,
      page: query.page,
      pageSize: query.pageSize,
    };
  }

  async get(userId: string, id: string): Promise<ClientWithBalance> {
    const row = await this.prisma.client.findFirst({
      where: { id, userId },
      include: { invoices: { select: { amount: true, amountPaid: true, status: true } } },
    });
    if (!row) throw new NotFoundException('Client not found');
    const { invoices, ...client } = row;
    return this.withBalance(client, invoices);
  }

  async create(userId: string, dto: ClientDto): Promise<Client> {
    const row = await this.prisma.client.create({ data: { userId, ...this.data(dto) } });
    return toClient(row);
  }

  async update(userId: string, id: string, dto: ClientDto): Promise<Client> {
    await this.require(userId, id);
    const row = await this.prisma.client.update({ where: { id }, data: this.data(dto) });
    // Keep the name printed on existing invoices in step with the client
    await this.prisma.invoice.updateMany({
      where: { userId, clientId: id },
      data: { clientName: row.name },
    });
    return toClient(row);
  }

  async remove(userId: string, id: string): Promise<{ deleted: true }> {
    await this.require(userId, id);
    const used = await this.prisma.invoice.count({ where: { userId, clientId: id } });
    if (used > 0) {
      throw new ConflictException(
        `This client has ${used} invoice${used === 1 ? '' : 's'}. Delete or void ${used === 1 ? 'it' : 'them'} first.`,
      );
    }
    await this.prisma.client.delete({ where: { id } });
    return { deleted: true };
  }

  private async require(userId: string, id: string) {
    const row = await this.prisma.client.findFirst({ where: { id, userId }, select: { id: true } });
    if (!row) throw new NotFoundException('Client not found');
  }

  private data(dto: ClientDto) {
    return {
      name: dto.name,
      email: dto.email ?? null,
      phone: dto.phone ?? null,
      address: dto.address ?? null,
      notes: dto.notes ?? null,
    };
  }

  // Drafts and voided invoices were never billed
  private withBalance(
    row: ClientRow,
    invoices: { amount: number; amountPaid: number; status: string }[],
  ): ClientWithBalance {
    const billed = invoices.filter((i) => i.status !== 'DRAFT' && i.status !== 'VOID');
    const total = billed.reduce((sum, i) => sum + i.amount, 0);
    const paid = billed.reduce((sum, i) => sum + i.amountPaid, 0);
    return {
      ...toClient(row),
      invoiceCount: invoices.length,
      billed: total,
      paid,
      balance: Math.max(0, total - paid),
    };
  }
}

@ApiTags('clients')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('clients')
export class ClientsController {
  constructor(private readonly clients: ClientsService) {}

  @Get()
  list(@CurrentUser() user: RequestUser, @Query() query: ListClientsQuery) {
    return this.clients.list(user.id, query);
  }

  @Get(':id')
  get(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.clients.get(user.id, id);
  }

  @Post()
  create(@CurrentUser() user: RequestUser, @Body() dto: ClientDto) {
    return this.clients.create(user.id, dto);
  }

  @Patch(':id')
  update(@CurrentUser() user: RequestUser, @Param('id') id: string, @Body() dto: ClientDto) {
    return this.clients.update(user.id, id, dto);
  }

  @Delete(':id')
  remove(@CurrentUser() user: RequestUser, @Param('id') id: string) {
    return this.clients.remove(user.id, id);
  }
}

@Module({
  controllers: [ClientsController],
  providers: [ClientsService],
  exports: [ClientsService],
})
export class ClientsModule {}
