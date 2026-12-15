# frozen_string_literal: true
# Seeds — idempotent, safe to run multiple times.
# Run: bundle exec hanami db seed

require "bcrypt"
require "time"

# ── Bootstrap super_admin account ──────────────────────────────────────────
# Creates the initial super_admin if one does not already exist.
# Set a unique SEED_ADMIN_PASSWORD before creating the initial account.
# The seed task never prints the password and does not change an existing account.
accounts_repo = Hanami.app.slices[:authentication]["repos.account_repo"]

admin_email = ENV.fetch("SEED_ADMIN_EMAIL", "admin@milk-schedule.local")

unless accounts_repo.find_by_email(admin_email)
  admin_password = ENV.fetch("SEED_ADMIN_PASSWORD", "")
  abort "Set a unique SEED_ADMIN_PASSWORD of at least 20 characters before creating the bootstrap account." if admin_password.length < 20

  accounts_repo.create(
    email:           admin_email,
    password_digest: BCrypt::Password.create(admin_password).to_s,
    role:            "super_admin",
    roles:           ["super_admin"],
    status:          "active",
  )
  puts "Bootstrap super_admin created: #{admin_email}. Change its password after first login."
else
  puts "Bootstrap super_admin already exists: #{admin_email}"
end

# ── Time slots ─────────────────────────────────────────────────────────────
puts "\nЗаполнение таблицы time_slots..."

time_slots = Hanami.app.slices[:admin]["relations.time_slots"]
slots = [
  { call_number: 1, start_time: Time.parse("08:30"), end_time: Time.parse("09:55") },
  { call_number: 2, start_time: Time.parse("10:10"), end_time: Time.parse("11:35") },
  { call_number: 3, start_time: Time.parse("11:45"), end_time: Time.parse("13:10") },
  { call_number: 4, start_time: Time.parse("14:00"), end_time: Time.parse("15:25") },
  { call_number: 5, start_time: Time.parse("15:35"), end_time: Time.parse("17:00") },
]

slots.each do |slot|
  unless time_slots.where(call_number: slot[:call_number]).exist?
    time_slots.insert(slot)
    puts "Добавлена пара №#{slot[:call_number]}"
  end
end

# ── Week types ─────────────────────────────────────────────────────────────
puts "\nЗаполнение таблицы week_types..."

week_type_repo = Hanami.app.slices[:admin]["relations.week_types"]
week_types = [
  { name: "Над чертой", code: "even" },
  { name: "Под чертой", code: "odd" },
  { name: "Общая",      code: "both" },
]

week_types.each do |wt|  # fixed: was `types.each` (wrong variable name)
  unless week_type_repo.where(code: wt[:code]).exist?
    week_type_repo.insert(wt)
    puts "Добавлен тип недели: #{wt[:name]}"
  end
end

puts "\nГотово!"
