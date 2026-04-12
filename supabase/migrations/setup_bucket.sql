-- Allow public access for SELECT (Since images need to be viewed in Grid apps)
CREATE POLICY "Public read access for field_captures"
ON storage.objects FOR SELECT
USING ( bucket_id = 'field_captures' );

-- Allow authenticated workers to INSERT captures
CREATE POLICY "Authenticated users can upload captures"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK ( bucket_id = 'field_captures' );

-- Allow authenticated workers to UPDATE or DELETE their own captures
CREATE POLICY "Authenticated users can delete their own captures"
ON storage.objects FOR DELETE
TO authenticated
USING ( bucket_id = 'field_captures' AND auth.uid() = owner );

CREATE POLICY "Authenticated users can update their own captures"
ON storage.objects FOR UPDATE
TO authenticated
USING ( bucket_id = 'field_captures' AND auth.uid() = owner );
