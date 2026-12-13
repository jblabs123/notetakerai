# NoteTaker.AI

An AI study tool that turns messy notes into study material: a clean summary, an interactive quiz (multiple choice, identification, true or false) or flashcards. Photos of notes are read with OCR.

## Credits

Originally built as a team project by **Rodlie Fuentes** (Lead Developer), **John Benedict Pitogo** (UI/UX Designer), **Earl Brian** (AI Engineer) and **Emelio Mondares** (DB Architect). Original repository: [Emils18/notetaker-ai](https://github.com/Emils18/notetaker-ai).

This fork is maintained by **John Benedict Pitogo** ([@jblabs123](https://github.com/jblabs123)) with the team's permission. Changes in this fork: bcrypt-hashed passwords and token-checked database functions (see `supabase/migrations`).

## Tech stack

- Next.js 14, React 18, TypeScript, Tailwind CSS
- Groq API (Llama 3.1 8B Instant) for summaries, quizzes and flashcards
- Tesseract.js for reading text from images
- Supabase for users, saved notes, the leaderboard and live stats

## Getting started

1. Install dependencies:

   ```bash
   npm install
   ```

2. Create a `.env.local` file in the project root:

   ```bash
   NEXT_PUBLIC_SUPABASE_URL=your-supabase-url
   NEXT_PUBLIC_SUPABASE_ANON_KEY=your-supabase-anon-key
   GROQ_API_KEY=your-groq-api-key
   ```

3. Run the development server and open http://localhost:3000:

   ```bash
   npm run dev
   ```
