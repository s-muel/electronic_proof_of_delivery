(function () {
  const PDFJS_URL = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.min.mjs';
  const PDFJS_WORKER_URL = 'https://cdn.jsdelivr.net/npm/pdfjs-dist@4.10.38/build/pdf.worker.min.mjs';
  const JSPDF_URL = 'https://cdn.jsdelivr.net/npm/jspdf@2.5.2/+esm';
  let librariesPromise;

  async function libraries() {
    if (!librariesPromise) {
      librariesPromise = Promise.all([import(PDFJS_URL), import(JSPDF_URL)]);
    }
    const [pdfjs, jspdf] = await librariesPromise;
    pdfjs.GlobalWorkerOptions.workerSrc = PDFJS_WORKER_URL;
    return { pdfjs, jsPDF: jspdf.jsPDF };
  }

  function fromBase64(value) {
    const binary = atob(value);
    const bytes = new Uint8Array(binary.length);
    for (let index = 0; index < binary.length; index += 1) bytes[index] = binary.charCodeAt(index);
    return bytes;
  }

  function toBase64(bytes) {
    const chunkSize = 0x8000;
    let binary = '';
    for (let offset = 0; offset < bytes.length; offset += chunkSize) {
      binary += String.fromCharCode(...bytes.subarray(offset, Math.min(offset + chunkSize, bytes.length)));
    }
    return btoa(binary);
  }

  async function rebuild(pdf, jsPDF, scale, quality) {
    let output;
    for (let pageNumber = 1; pageNumber <= pdf.numPages; pageNumber += 1) {
      const page = await pdf.getPage(pageNumber);
      const viewport = page.getViewport({ scale });
      const canvas = document.createElement('canvas');
      canvas.width = Math.ceil(viewport.width);
      canvas.height = Math.ceil(viewport.height);
      const context = canvas.getContext('2d', { alpha: false });
      context.fillStyle = '#ffffff';
      context.fillRect(0, 0, canvas.width, canvas.height);
      await page.render({ canvasContext: context, viewport }).promise;
      const image = canvas.toDataURL('image/jpeg', quality);
      const orientation = viewport.width > viewport.height ? 'landscape' : 'portrait';
      if (!output) {
        output = new jsPDF({
          orientation,
          unit: 'px',
          format: [viewport.width, viewport.height],
          compress: true,
          hotfixes: ['px_scaling'],
        });
      } else {
        output.addPage([viewport.width, viewport.height], orientation);
      }
      output.addImage(image, 'JPEG', 0, 0, viewport.width, viewport.height, undefined, 'FAST');
      canvas.width = 1;
      canvas.height = 1;
      page.cleanup();
    }
    return new Uint8Array(output.output('arraybuffer'));
  }

  window.compressPdfForUpload = async function (base64, targetBytes) {
    try {
      const input = fromBase64(base64);
      const { pdfjs, jsPDF } = await libraries();
      // PDF.js may transfer this buffer to its worker. Preserve the original
      // for the size comparison and fallback when rebuilding makes it larger.
      const pdf = await pdfjs.getDocument({ data: input.slice() }).promise;
      const attempts = [
        { scale: 1.25, quality: 0.68 },
        { scale: 1.0, quality: 0.52 },
        { scale: 0.82, quality: 0.42 },
      ];
      let smallest = input;
      for (const attempt of attempts) {
        const candidate = await rebuild(pdf, jsPDF, attempt.scale, attempt.quality);
        if (candidate.length < smallest.length) smallest = candidate;
        if (candidate.length <= targetBytes) break;
      }
      await pdf.destroy();
      return JSON.stringify({ ok: true, size: smallest.length, base64: toBase64(smallest) });
    } catch (error) {
      return JSON.stringify({ ok: false, error: error && error.message ? error.message : String(error) });
    }
  };
})();
