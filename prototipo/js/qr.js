/**
 * BoxHomeQR — Generador QR puro en JavaScript (ISO/IEC 18004, modo Byte, ECC M, V1–V6).
 * Cero dependencias externas: funciona tanto bajo file:// como HTTP local.
 */
(function (global) {
  'use strict';

  var GF_EXP = new Uint8Array(512);
  var GF_LOG = new Uint8Array(256);
  (function initGF() {
    var x = 1;
    for (var i = 0; i < 255; i++) {
      GF_EXP[i] = x;
      GF_LOG[x] = i;
      x <<= 1;
      if (x & 0x100) x ^= 0x11d;
    }
    for (var j = 255; j < 512; j++) {
      GF_EXP[j] = GF_EXP[j - 255];
    }
  })();

  function gfMul(a, b) {
    if (a === 0 || b === 0) return 0;
    return GF_EXP[GF_LOG[a] + GF_LOG[b]];
  }

  function rsGeneratorPoly(degree) {
    var poly = [1];
    for (var i = 0; i < degree; i++) {
      var next = new Array(poly.length + 1).fill(0);
      var factor = GF_EXP[i];
      for (var j = 0; j < poly.length; j++) {
        next[j] ^= poly[j];
        next[j + 1] ^= gfMul(poly[j], factor);
      }
      poly = next;
    }
    return poly;
  }

  function rsCompute(data, ecCount) {
    var gen = rsGeneratorPoly(ecCount);
    var res = data.slice();
    for (var z = 0; z < ecCount; z++) res.push(0);
    for (var i = 0; i < data.length; i++) {
      var coef = res[i];
      if (coef !== 0) {
        for (var j = 0; j < gen.length; j++) {
          res[i + j] ^= gfMul(gen[j], coef);
        }
      }
    }
    return res.slice(data.length);
  }

  // Especificación ECC Nivel M (00) para versiones 1..6
  var VERSIONS = [
    null,
    { size: 21, totalData: 16, blocks: 1, dataPerBlock: 16, ecPerBlock: 10, rem: 0, align: [] },
    { size: 25, totalData: 28, blocks: 1, dataPerBlock: 28, ecPerBlock: 16, rem: 7, align: [6, 18] },
    { size: 29, totalData: 44, blocks: 1, dataPerBlock: 44, ecPerBlock: 26, rem: 7, align: [6, 22] },
    { size: 33, totalData: 64, blocks: 2, dataPerBlock: 32, ecPerBlock: 18, rem: 7, align: [6, 26] },
    { size: 37, totalData: 86, blocks: 2, dataPerBlock: 43, ecPerBlock: 24, rem: 7, align: [6, 30] },
    { size: 41, totalData: 108, blocks: 4, dataPerBlock: 27, ecPerBlock: 16, rem: 7, align: [6, 34] }
  ];

  function encodeUtf8Bytes(str) {
    if (typeof TextEncoder !== 'undefined') {
      return Array.from(new TextEncoder().encode(str));
    }
    var out = [];
    for (var i = 0; i < str.length; i++) {
      var c = str.charCodeAt(i);
      if (c < 128) out.push(c);
      else if (c < 2048) out.push((c >> 6) | 192, (c & 63) | 128);
      else out.push((c >> 12) | 224, ((c >> 6) & 63) | 128, (c & 63) | 128);
    }
    return out;
  }

  function pushBits(bits, val, len) {
    for (var i = len - 1; i >= 0; i--) {
      bits.push((val >>> i) & 1);
    }
  }

  function buildCodewords(text) {
    var bytes = encodeUtf8Bytes(text);
    var version = 0;
    for (var v = 1; v < VERSIONS.length; v++) {
      // 4 bits modo + 8 bits longitud + 8*N bytes
      if (bytes.length + 2 <= VERSIONS[v].totalData) {
        version = v;
        break;
      }
    }
    if (!version) {
      version = 6;
      bytes = bytes.slice(0, VERSIONS[6].totalData - 2);
    }
    var spec = VERSIONS[version];
    var bits = [];
    pushBits(bits, 0x4, 4); // Modo Byte
    pushBits(bits, bytes.length, 8);
    for (var i = 0; i < bytes.length; i++) {
      pushBits(bits, bytes[i], 8);
    }

    var capacityBits = spec.totalData * 8;
    var termLen = Math.min(4, capacityBits - bits.length);
    for (var t = 0; t < termLen; t++) bits.push(0);
    while (bits.length % 8 !== 0) bits.push(0);

    var padBytes = [0xec, 0x11];
    var p = 0;
    while (bits.length < capacityBits) {
      pushBits(bits, padBytes[p % 2], 8);
      p++;
    }

    var dataCodewords = [];
    for (var b = 0; b < bits.length; b += 8) {
      var byteVal = 0;
      for (var k = 0; k < 8; k++) byteVal = (byteVal << 1) | bits[b + k];
      dataCodewords.push(byteVal);
    }

    var dataBlocks = [];
    var ecBlocks = [];
    var offset = 0;
    for (var blk = 0; blk < spec.blocks; blk++) {
      var slice = dataCodewords.slice(offset, offset + spec.dataPerBlock);
      offset += spec.dataPerBlock;
      dataBlocks.push(slice);
      ecBlocks.push(rsCompute(slice, spec.ecPerBlock));
    }

    var finalBits = [];
    for (var di = 0; di < spec.dataPerBlock; di++) {
      for (var db = 0; db < spec.blocks; db++) {
        pushBits(finalBits, dataBlocks[db][di], 8);
      }
    }
    for (var ei = 0; ei < spec.ecPerBlock; ei++) {
      for (var eb = 0; eb < spec.blocks; eb++) {
        pushBits(finalBits, ecBlocks[eb][ei], 8);
      }
    }
    for (var r = 0; r < spec.rem; r++) finalBits.push(0);

    return { version: version, spec: spec, bits: finalBits };
  }

  function createMatrix(size) {
    var m = [];
    var f = [];
    for (var r = 0; r < size; r++) {
      m.push(new Int8Array(size));
      f.push(new Uint8Array(size));
    }
    return { modules: m, fixed: f, size: size };
  }

  function setModule(mat, r, c, val, isFixed) {
    if (r < 0 || c < 0 || r >= mat.size || c >= mat.size) return;
    mat.modules[r][c] = val ? 1 : 0;
    if (isFixed) mat.fixed[r][c] = 1;
  }

  function drawFinder(mat, top, left) {
    for (var r = -1; r <= 7; r++) {
      for (var c = -1; c <= 7; c++) {
        var rr = top + r;
        var cc = left + c;
        if (rr < 0 || cc < 0 || rr >= mat.size || cc >= mat.size) continue;
        var inOuter = r >= 0 && r <= 6 && c >= 0 && c <= 6;
        var isBorder = r === 0 || r === 6 || c === 0 || c === 6;
        var isCenter = r >= 2 && r <= 4 && c >= 2 && c <= 4;
        setModule(mat, rr, cc, inOuter && (isBorder || isCenter), true);
      }
    }
  }

  function drawAlignment(mat, cr, cc) {
    for (var r = -2; r <= 2; r++) {
      for (var c = -2; c <= 2; c++) {
        var dark = Math.abs(r) === 2 || Math.abs(c) === 2 || (r === 0 && c === 0);
        setModule(mat, cr + r, cc + c, dark, true);
      }
    }
  }

  function setupPatterns(mat, spec) {
    var size = mat.size;
    drawFinder(mat, 0, 0);
    drawFinder(mat, 0, size - 7);
    drawFinder(mat, size - 7, 0);

    for (var i = 8; i < size - 8; i++) {
      setModule(mat, 6, i, i % 2 === 0, true);
      setModule(mat, i, 6, i % 2 === 0, true);
    }

    if (spec.align.length >= 2) {
      var a0 = spec.align[0];
      var a1 = spec.align[1];
      var coords = [[a0, a0], [a0, a1], [a1, a0], [a1, a1]];
      for (var k = 0; k < coords.length; k++) {
        var ar = coords[k][0];
        var ac = coords[k][1];
        if (!mat.fixed[ar][ac]) drawAlignment(mat, ar, ac);
      }
    }

    // Dark module obligatorio
    setModule(mat, size - 8, 8, 1, true);

    // Reservar zonas de format info
    for (var j = 0; j < 9; j++) {
      if (j !== 6) {
        if (!mat.fixed[8][j]) mat.fixed[8][j] = 1;
        if (!mat.fixed[j][8]) mat.fixed[j][8] = 1;
      }
    }
    for (var m = 0; m < 8; m++) {
      if (!mat.fixed[8][size - 1 - m]) mat.fixed[8][size - 1 - m] = 1;
      if (!mat.fixed[size - 1 - m][8]) mat.fixed[size - 1 - m][8] = 1;
    }
  }

  function placeData(mat, bits) {
    var size = mat.size;
    var bitIdx = 0;
    var upward = true;
    for (var col = size - 1; col >= 1; col -= 2) {
      if (col === 6) col--;
      for (var step = 0; step < size; step++) {
        var r = upward ? size - 1 - step : step;
        for (var dx = 0; dx < 2; dx++) {
          var c = col - dx;
          if (!mat.fixed[r][c]) {
            var bit = bitIdx < bits.length ? bits[bitIdx++] : 0;
            mat.modules[r][c] = bit;
          }
        }
      }
      upward = !upward;
    }
  }

  function maskCondition(mask, r, c) {
    switch (mask) {
      case 0: return (r + c) % 2 === 0;
      case 1: return r % 2 === 0;
      case 2: return c % 3 === 0;
      case 3: return (r + c) % 3 === 0;
      case 4: return (Math.floor(r / 2) + Math.floor(c / 3)) % 2 === 0;
      case 5: return ((r * c) % 2) + ((r * c) % 3) === 0;
      case 6: return (((r * c) % 2) + ((r * c) % 3)) % 2 === 0;
      case 7: return (((r + c) % 2) + ((r * c) % 3)) % 2 === 0;
    }
    return false;
  }

  function formatBitsForMask(mask) {
    // ECC M = 00 -> 5 bits = mask (0..7)
    var data = mask; // (0 << 3) | mask
    var rem = data << 10;
    var poly = 0x537;
    for (var i = 14; i >= 10; i--) {
      if ((rem >>> i) & 1) {
        rem ^= poly << (i - 10);
      }
    }
    return ((data << 10) | rem) ^ 0x5412;
  }

  function writeFormatInfo(mat, mask) {
    var fmt = formatBitsForMask(mask);
    var size = mat.size;
    for (var i = 0; i < 15; i++) {
      var bit = (fmt >>> i) & 1;
      // Vertical + horizontal copy 1 (MSB at i=14 -> (8,0))
      if (i < 6) mat.modules[i][8] = bit;
      else if (i < 8) mat.modules[i + 1][8] = bit;
      else mat.modules[size - 15 + i][8] = bit;

      if (i < 8) mat.modules[8][size - 1 - i] = bit;
      else if (i < 9) mat.modules[8][7] = bit;
      else mat.modules[8][14 - i] = bit;
    }
  }

  function cloneAndApplyMask(baseMat, mask) {
    var size = baseMat.size;
    var mat = createMatrix(size);
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        mat.fixed[r][c] = baseMat.fixed[r][c];
        var v = baseMat.modules[r][c];
        if (!baseMat.fixed[r][c] && maskCondition(mask, r, c)) {
          v ^= 1;
        }
        mat.modules[r][c] = v;
      }
    }
    writeFormatInfo(mat, mask);
    return mat;
  }

  function penaltyScore(mat) {
    var size = mat.size;
    var m = mat.modules;
    var score = 0;
    var darkCount = 0;

    // Rule 1: runs >= 5
    for (var r = 0; r < size; r++) {
      var runR = 1;
      var runC = 1;
      for (var c = 0; c < size; c++) {
        if (m[r][c]) darkCount++;
        if (c > 0) {
          if (m[r][c] === m[r][c - 1]) runR++;
          else {
            if (runR >= 5) score += 3 + (runR - 5);
            runR = 1;
          }
          if (m[c][r] === m[c - 1][r]) runC++;
          else {
            if (runC >= 5) score += 3 + (runC - 5);
            runC = 1;
          }
        }
      }
      if (runR >= 5) score += 3 + (runR - 5);
      if (runC >= 5) score += 3 + (runC - 5);
    }

    // Rule 2: 2x2 blocks
    for (var r2 = 0; r2 < size - 1; r2++) {
      for (var c2 = 0; c2 < size - 1; c2++) {
        var v = m[r2][c2];
        if (v === m[r2][c2 + 1] && v === m[r2 + 1][c2] && v === m[r2 + 1][c2 + 1]) {
          score += 3;
        }
      }
    }

    // Rule 4: dark ratio
    var pct = (darkCount * 100) / (size * size);
    var prev5 = Math.floor(pct / 5) * 5;
    var next5 = prev5 + 5;
    score += Math.min(Math.abs(prev5 - 50) / 5, Math.abs(next5 - 50) / 5) * 10;
    return score;
  }

  function encodeMatrix(text) {
    var payload = buildCodewords(text);
    var baseMat = createMatrix(payload.spec.size);
    setupPatterns(baseMat, payload.spec);
    placeData(baseMat, payload.bits);

    var bestMat = null;
    var bestScore = Infinity;
    for (var mask = 0; mask < 8; mask++) {
      var candidate = cloneAndApplyMask(baseMat, mask);
      var s = penaltyScore(candidate);
      if (s < bestScore) {
        bestScore = s;
        bestMat = candidate;
      }
    }
    return bestMat;
  }

  function toSvg(text, opts) {
    opts = opts || {};
    var margin = typeof opts.margin === 'number' ? opts.margin : 2;
    var color = opts.color || '#0F172A';
    var bg = opts.bg || '#FFFFFF';
    var cls = opts.className ? ' class="' + opts.className + '"' : '';
    var mat = encodeMatrix(text);
    var total = mat.size + margin * 2;
    var pathParts = [];
    for (var r = 0; r < mat.size; r++) {
      for (var c = 0; c < mat.size; c++) {
        if (mat.modules[r][c]) {
          pathParts.push('M' + (c + margin) + ',' + (r + margin) + 'h1v1h-1z');
        }
      }
    }
    return (
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' +
      total +
      ' ' +
      total +
      '" shape-rendering="crispEdges"' +
      cls +
      ' role="img" aria-label="Código QR para ' +
      String(text).replace(/"/g, '&quot;') +
      '">' +
      '<rect width="' +
      total +
      '" height="' +
      total +
      '" fill="' +
      bg +
      '"/>' +
      '<path d="' +
      pathParts.join('') +
      '" fill="' +
      color +
      '"/>' +
      '</svg>'
    );
  }

  global.BoxHomeQR = {
    encodeMatrix: encodeMatrix,
    toSvg: toSvg
  };
})(typeof window !== 'undefined' ? window : globalThis);
