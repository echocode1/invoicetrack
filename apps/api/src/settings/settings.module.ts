import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Injectable,
  Module,
  Put,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import {
  IsEmail,
  IsInt,
  IsOptional,
  IsString,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateIf,
} from 'class-validator';
import type { BusinessProfile as ProfileRow } from '@prisma/client';
import type { BusinessProfile, BusinessProfileInput } from '@invoicetrack/types';
import { CurrentUser, JwtAuthGuard, type RequestUser } from '../auth/jwt-auth.guard';
import { PrismaService } from '../prisma/prisma.module';

const blankToNull = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() || null : value;

// PNG or JPEG only, around 300 KB once decoded
const LOGO = /^data:image\/(png|jpeg);base64,[A-Za-z0-9+/=]+$/;
const MAX_LOGO_CHARS = 400_000;

export class UpdateProfileDto implements BusinessProfileInput {
  @IsString()
  @MaxLength(120)
  @Transform(({ value }) => (typeof value === 'string' ? value.trim() : value))
  businessName!: string;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsEmail() @MaxLength(254) email!:
    string | null;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsString() @MaxLength(40) phone!:
    string | null;
  @Transform(blankToNull) @ValidateIf((_, v) => v !== null) @IsString() @MaxLength(300) address!:
    string | null;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(MAX_LOGO_CHARS)
  @Matches(LOGO, { message: 'Logo must be a PNG or JPEG image' })
  logo!: string | null;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(600)
  bankDetails!: string | null;
  @IsString()
  @Matches(/^[A-Z]{3}$/, { message: 'Currency must be a 3 letter code such as NGN' })
  currency!: string;
  @IsString()
  @Matches(/^[A-Za-z0-9]{1,8}$/, { message: 'Prefix can use up to 8 letters or numbers' })
  invoicePrefix!: string;
  @IsOptional() @IsInt() @Min(1) @Max(999_999) nextNumber?: number;
  @IsInt() @Min(0) @Max(365) defaultDueDays!: number;
  @IsInt() @Min(0) @Max(10_000) defaultTaxBps!: number;
  @Transform(blankToNull)
  @ValidateIf((_, v) => v !== null)
  @IsString()
  @MaxLength(1000)
  defaultNotes!: string | null;
}

export function toProfile(row: ProfileRow): BusinessProfile {
  return {
    businessName: row.businessName,
    email: row.email,
    phone: row.phone,
    address: row.address,
    logo: row.logo,
    bankDetails: row.bankDetails,
    currency: row.currency,
    invoicePrefix: row.invoicePrefix,
    nextNumber: row.nextNumber,
    defaultDueDays: row.defaultDueDays,
    defaultTaxBps: row.defaultTaxBps,
    defaultNotes: row.defaultNotes,
  };
}

@Injectable()
export class SettingsService {
  constructor(private readonly prisma: PrismaService) {}

  // Created on first use, so older accounts need no migration step
  getRow(userId: string): Promise<ProfileRow> {
    return this.prisma.businessProfile.upsert({
      where: { userId },
      create: { userId },
      update: {},
    });
  }

  async get(userId: string): Promise<BusinessProfile> {
    return toProfile(await this.getRow(userId));
  }

  async update(userId: string, dto: UpdateProfileDto): Promise<BusinessProfile> {
    const current = await this.getRow(userId);
    const taken = dto.nextNumber ?? current.nextNumber;
    if (taken < current.nextNumber) {
      // A lower number could collide with invoices that already exist
      const clash = await this.prisma.invoice.count({
        where: { userId, number: { startsWith: `${dto.invoicePrefix}-` } },
      });
      if (clash > 0) {
        throw new BadRequestException('The next number cannot go backwards once invoices exist');
      }
    }
    const row = await this.prisma.businessProfile.update({
      where: { userId },
      data: {
        businessName: dto.businessName,
        email: dto.email,
        phone: dto.phone,
        address: dto.address,
        logo: dto.logo,
        bankDetails: dto.bankDetails,
        currency: dto.currency,
        invoicePrefix: dto.invoicePrefix.toUpperCase(),
        nextNumber: taken,
        defaultDueDays: dto.defaultDueDays,
        defaultTaxBps: dto.defaultTaxBps,
        defaultNotes: dto.defaultNotes,
      },
    });
    return toProfile(row);
  }
}

@ApiTags('settings')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('settings')
export class SettingsController {
  constructor(private readonly settings: SettingsService) {}

  @Get('profile')
  get(@CurrentUser() user: RequestUser) {
    return this.settings.get(user.id);
  }

  @Put('profile')
  update(@CurrentUser() user: RequestUser, @Body() dto: UpdateProfileDto) {
    return this.settings.update(user.id, dto);
  }
}

@Module({
  controllers: [SettingsController],
  providers: [SettingsService],
  exports: [SettingsService],
})
export class SettingsModule {}
