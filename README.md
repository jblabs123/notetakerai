# NoteTaker.AI

An AI study tool that turns messy notes into study material: a clean summary, an interactive quiz (multiple choice, identification, true or false) or flashcards. Photos of notes are read with OCR.

## Credits

Originally built by **Emelio Mondares** ([@Emils18](https://github.com/Emils18)) — original repository: [Emils18/notetaker-ai](https://github.com/Emils18/notetaker-ai).
Forked with his permission and maintained by **John Benedict Pitogo** ([@jblabs123](https://github.com/jblabs123)).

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
