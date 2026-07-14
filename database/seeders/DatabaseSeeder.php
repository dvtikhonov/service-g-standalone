<?php

declare(strict_types=1);

namespace Database\Seeders;

use App\Enums\TaskStatus;
use App\Enums\UserRole;
use App\Models\Task;
use App\Models\User;
use Illuminate\Database\Console\Seeds\WithoutModelEvents;
use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    use WithoutModelEvents;

    /**
     * DEMO-учётки UI (пароль: password):
     * - admin@example.com / password (admin)
     * - user@example.com / password (user)
     *
     * Без factories/faker: в Docker-образе composer install --no-dev.
     * Идемпотентно: повторный seed при уже существующих демо-пользователях пропускается.
     */
    public function run(): void
    {
        if (User::query()->where('email', 'admin@example.com')->exists()) {
            $this->command?->info('DEMO users already present, skipping seed.');

            return;
        }

        $admin = User::query()->create([
            'name' => 'Admin User',
            'email' => 'admin@example.com',
            'password' => 'password',
            'email_verified_at' => now(),
            'role' => UserRole::Admin,
        ]);

        $user = User::query()->create([
            'name' => 'Regular User',
            'email' => 'user@example.com',
            'password' => 'password',
            'email_verified_at' => now(),
            'role' => UserRole::User,
        ]);

        foreach ([
            ['Plan demo sprint', TaskStatus::Pending],
            ['Review API routes', TaskStatus::InProgress],
            ['Ship listtodo gateway', TaskStatus::Completed],
        ] as [$title, $status]) {
            Task::query()->create([
                'user_id' => $admin->id,
                'title' => $title,
                'description' => 'DEMO task',
                'due_date' => now()->addDays(7)->toDateString(),
                'status' => $status,
            ]);
        }

        foreach ([
            ['Buy groceries', TaskStatus::Pending],
            ['Write notes', TaskStatus::InProgress],
            ['Done yesterday', TaskStatus::Completed],
        ] as [$title, $status]) {
            Task::query()->create([
                'user_id' => $user->id,
                'title' => $title,
                'description' => 'DEMO task',
                'due_date' => now()->addDays(3)->toDateString(),
                'status' => $status,
            ]);
        }
    }
}
