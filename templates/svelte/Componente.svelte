<script lang="ts">
  let { titulo = "{{_file_name_}}" }: { titulo?: string } = $props();
  let contador = $state(0);
</script>

<section>
  <h2>{titulo}</h2>
  <button onclick={() => contador++}>Cliques: {contador}</button>
  {{_cursor_}}
</section>

<style>
  section {
    display: flex;
    flex-direction: column;
    gap: 0.5rem;
  }
</style>
