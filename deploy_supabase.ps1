Remove-Item "c:\Project\Grid\supabase\migrations\add_dates_to_tasks.sql" -Force -ErrorAction SilentlyContinue
Remove-Item "c:\Project\Grid\supabase\migrations\seed_data.sql" -Force -ErrorAction SilentlyContinue
Remove-Item "c:\Project\Grid\supabase\migrations\setup_bucket.sql" -Force -ErrorAction SilentlyContinue

echo ">> Linking Supabase Project..."
supabase link --project-ref uqhdkkersejobsxyghfb --password "Veisvogel123@@"

echo ">> Pushing Database Schema Migrations..."
supabase db push --password "Veisvogel123@@"

echo ">> Setting Supabase Secrets for Action Endpoints..."
supabase secrets set --env-file c:\Project\Grid\supabase\functions\.env

echo ">> Deploying Edge Functions..."
supabase functions deploy livekit_token --no-verify-jwt --project-ref uqhdkkersejobsxyghfb
