import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsDateString,
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  MinLength,
  ValidateNested,
} from 'class-validator';
import { INVOICE_STATUSES, type InvoiceStatus } from '@invoicetrack/types';

const trim = ({ value }: { value: unknown }) => (typeof value === 'string' ? value.trim() : value);

export class InvoiceItemDto {
  @Transform(trim) @IsString() @MinLength(1) @MaxLength(300) description!: string;
  @IsNumber({ maxDecimalPlaces: 2 }) @Min(0.01) @Max(1_000_000) quantity!: number;
  @IsInt() @Min(0) @Max(2_000_000_000) unitPrice!: number;
}

export class InvoiceDto {
  @IsString() @MinLength(1) clientId!: string;
  @IsDateString() issuedAt!: string;
  @IsDateString() dueAt!: string;
  @IsOptional() @IsString() @Matches(/^[A-Z]{3}$/) currency?: string;
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => InvoiceItemDto)
  items!: InvoiceItemDto[];
  @IsIn(['PERCENT', 'FIXED']) discountType!: 'PERCENT' | 'FIXED';
  @IsInt() @Min(0) @Max(2_000_000_000) discountValue!: number;
  @IsInt() @Min(0) @Max(10_000) taxBps!: number;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(1000) notes?: string;
}

export class ListInvoicesQuery {
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(50) pageSize = 10;
  @IsOptional() @IsIn(INVOICE_STATUSES) status?: InvoiceStatus;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(80) search?: string;
  @IsOptional() @IsString() clientId?: string;
}

export class RecordPaymentDto {
  @IsInt() @Min(1) @Max(2_000_000_000) amount!: number;
  @IsIn(['TRANSFER', 'CASH', 'OTHER']) method!: 'TRANSFER' | 'CASH' | 'OTHER';
  @IsOptional() @IsDateString() paidAt?: string;
  @IsOptional() @Transform(trim) @IsString() @MaxLength(300) note?: string;
}
