import { ConflictException, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import type { AuthResponse, AuthUser } from '@invoicetrack/types';
import * as bcrypt from 'bcryptjs';
import { PrismaService } from '../prisma/prisma.module';
import type { LoginDto, SignUpDto } from './auth.dto';

const ROUNDS = 10;
// Compared against when the email is unknown, so timing does not reveal which accounts exist
const DUMMY_HASH = bcrypt.hashSync('not-a-real-password', ROUNDS);

@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
  ) {}

  async signUp(dto: SignUpDto): Promise<AuthResponse> {
    try {
      const user = await this.prisma.user.create({
        data: {
          email: dto.email,
          name: dto.name?.trim() || null,
          passwordHash: await bcrypt.hash(dto.password, ROUNDS),
        },
      });
      return this.issue(user);
    } catch (error) {
      if ((error as { code?: string }).code === 'P2002') {
        throw new ConflictException('An account with this email already exists');
      }
      throw error;
    }
  }

  async login(dto: LoginDto): Promise<AuthResponse> {
    const user = await this.prisma.user.findUnique({ where: { email: dto.email } });
    const ok = await bcrypt.compare(dto.password, user?.passwordHash || DUMMY_HASH);
    if (!user || !ok) throw new UnauthorizedException('Invalid email or password');
    return this.issue(user);
  }

  async me(id: string): Promise<AuthUser> {
    const user = await this.prisma.user.findUnique({ where: { id } });
    if (!user) throw new UnauthorizedException('Account no longer exists');
    return this.toUser(user);
  }

  private issue(user: AuthUser): AuthResponse {
    return { token: this.jwt.sign({ sub: user.id, email: user.email }), user: this.toUser(user) };
  }

  private toUser({ id, email, name }: AuthUser): AuthUser {
    return { id, email, name };
  }
}
