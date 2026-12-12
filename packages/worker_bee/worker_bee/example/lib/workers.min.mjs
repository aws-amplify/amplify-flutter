// Compiles a dart2wasm-generated main module from `source` which can then
// be instantiated via the `instantiate` method.
//
// `source` needs to be a `Response` object (or promise thereof) e.g. created
// via the `fetch()` JS API.
export async function compileStreaming(source) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(
      await _compileStreaming(source, builtins), builtins);
}

// Compiles a dart2wasm-generated wasm module from `bytes` which is then
// instantiable via the `instantiate` method.
export async function compile(bytes) {
  const builtins = {builtins: ['js-string'], importedStringConstants: ''};
  return new CompiledApp(await WebAssembly.compile(bytes, builtins), builtins);
}

let _isCompileStreamingSupported;
async function _compileStreaming(source, builtins) {
  _isCompileStreamingSupported ??= WebAssembly.compileStreaming(
    new Response(
      new Uint8Array([0,97,115,109,1,0,0,0,1,4,1,96,0,0,2,23,1,14,119,97,115,109,58,106,115,45,115,116,114,105,110,103,4,99,97,115,116,0,0]),
      {headers: {'Content-Type': 'application/wasm'}},
    ),
    builtins,
  ).then(() => false, (e) => e instanceof WebAssembly.CompileError);
  if (await _isCompileStreamingSupported) {
    return WebAssembly.compileStreaming(source, builtins);
  }
  return WebAssembly.compile(await (await source).arrayBuffer(), builtins);
}

class CompiledApp {
  constructor(module, builtins) {
    this.module = module;
    this.builtins = builtins;
  }

  // The second argument is an options object containing:
  // `loadDeferredModules` is a JS function that takes an array of module names
  //   matching wasm files produced by the dart2wasm compiler. It also takes a
  //   callback that should be invoked for each loaded module with 2 arguments:
  //   (1) the module name, (2) the loaded module in a format supported by
  //   `WebAssembly.compile` or `WebAssembly.compileStreaming`. The callback
  //   returns a Promise that resolves when the module is instantiated.
  //   loadDeferredModules should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  // `loadDeferredId` is a JS function that takes load ID produced by the
  //   compiler when the `use-load-ids` option is passed. Each load ID maps to
  //   one or more wasm files as specified in the emitted JSON file. It also
  //   takes a callback that should be invoked for each loaded module with 2
  //   arguments: (1) the module name, (2) the loaded module in a format
  //   supported by `WebAssembly.compile` or `WebAssembly.compileStreaming`.
  //   The callback returns a Promise that resolves when the module is
  //   instantiated.
  //   loadDeferredId should return a Promise that resolves when all the
  //   modules have been loaded and the callback promises have resolved.
  async instantiate(additionalImports, {loadDeferredModules, loadDeferredId} = {}) {
    let dartInstance;

    // Prints to the console
    function printToConsole(value) {
      if (typeof dartPrint == "function") {
        dartPrint(value);
        return;
      }
      if (typeof console == "object" && typeof console.log != "undefined") {
        console.log(value);
        return;
      }
      if (typeof print == "function") {
        print(value);
        return;
      }

      throw "Unable to print message: " + value;
    }

    // A special symbol attached to functions that wrap Dart functions.
    const jsWrappedDartFunctionSymbol = Symbol("JSWrappedDartFunction");

    function finalizeWrapper(dartFunction, wrapped) {
      wrapped.dartFunction = dartFunction;
      wrapped[jsWrappedDartFunctionSymbol] = true;
      return wrapped;
    }

    // Imports
    const dart2wasm = {
            AB: o => typeof o === 'function' && o[jsWrappedDartFunctionSymbol] === true,
      AC: (x0,x1,x2) => new Uint8Array(x0,x1,x2),
      B: s => printToConsole(s),
      BB: f => f.dartFunction,
      BC: (x0,x1,x2) => new DataView(x0,x1,x2),
      C: Function.prototype.call.bind(Number.prototype.toString),
      CB: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      CC: (o, p) => o[p],
      D: Function.prototype.call.bind(BigInt.prototype.toString),
      DB: (wasmFunction,f) => finalizeWrapper(f, function(x0,x1) { return wasmFunction(f,arguments.length,x0,x1) }),
      DC: (b, o) => new DataView(b, o),
      E: (exn) => {
        let stackString = exn.toString();
        let frames = stackString.split('\n');
        let drop = 4;
        if (frames[0].startsWith('Error')) {
            drop += 1;
        }
        return frames.slice(drop).join('\n');
      },
      EB: (p, s, f) => p.then(s, (e) => f(e, e === undefined)),
      EC: (b, o, l) => new DataView(b, o, l),
      F: () => new Error().stack,
      FB: Function.prototype.call.bind(Object.getOwnPropertyDescriptor(DataView.prototype, 'byteLength').get),
      FC: o => o.byteOffset,
      G: s => JSON.stringify(s),
      GB: o => o.buffer,
      GC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float64Array) return 1;
        return 2;
      },
      H: Function.prototype.call.bind(Number.prototype.toString),
      HB: (o) => new DataView(o.buffer, o.byteOffset, o.byteLength),
      HC: Function.prototype.call.bind(DataView.prototype.setFloat64),
      I: Function.prototype.call.bind(String.prototype.indexOf),
      IB: Function.prototype.call.bind(DataView.prototype.getFloat64),
      IC: Function.prototype.call.bind(DataView.prototype.setFloat32),
      J: o => o,
      JB: Function.prototype.call.bind(DataView.prototype.getFloat32),
      JC: (t, s) => t.set(s),
      K: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'number') return 1;
        return 2;
      },
      KB: Function.prototype.call.bind(DataView.prototype.getUint32),
      KC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Float32Array) return 1;
        return 2;
      },
      L: x0 => x0.index,
      LB: Function.prototype.call.bind(DataView.prototype.getInt32),
      LC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint32Array) return 1;
        return 2;
      },
      M: o => String(o),
      MB: Function.prototype.call.bind(DataView.prototype.getUint16),
      MC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int32Array) return 1;
        return 2;
      },
      N: o => o === undefined,
      NB: Function.prototype.call.bind(DataView.prototype.getInt16),
      NC: o => o instanceof Uint16Array,
      O: (x0,x1) => x0.exec(x1),
      OB: Function.prototype.call.bind(DataView.prototype.getUint8),
      OC: o => o instanceof Int16Array,
      P: (x0,x1) => { x0.lastIndex = x1 },
      PB: Function.prototype.call.bind(DataView.prototype.getInt8),
      PC: o => o instanceof Uint8ClampedArray,
      Q: o => o,
      QB: (o, i) => o[i],
      QC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Uint8Array) return 1;
        return 2;
      },
      R: (s, m) => {
        try {
          return new RegExp(s, m);
        } catch (e) {
          return String(e);
        }
      },
      RB: o => o.length,
      RC: Function.prototype.call.bind(DataView.prototype.setInt32),
      S: o => o instanceof RegExp,
      SB: o => {
        if (o === undefined) return 1;
        var type = typeof o;
        if (type === 'boolean') return 2;
        if (type === 'number') return 3;
        if (type === 'string') return 4;
        if (o instanceof Array) return 5;
        if (ArrayBuffer.isView(o)) {
          if (o instanceof Int8Array) return 6;
          if (o instanceof Uint8Array) return 7;
          if (o instanceof Uint8ClampedArray) return 8;
          if (o instanceof Int16Array) return 9;
          if (o instanceof Uint16Array) return 10;
          if (o instanceof Int32Array) return 11;
          if (o instanceof Uint32Array) return 12;
          if (o instanceof Float32Array) return 13;
          if (o instanceof Float64Array) return 14;
          if (o instanceof DataView) return 15;
        }
        if (o instanceof ArrayBuffer) return 16;
        // Feature check for `SharedArrayBuffer` before doing a type-check.
        if (globalThis.SharedArrayBuffer !== undefined &&
            o instanceof SharedArrayBuffer) {
            return 17;
        }
        if (o instanceof Promise) return 18;
        return 19;
      },
      SC: Function.prototype.call.bind(DataView.prototype.setUint32),
      T: (string, times) => string.repeat(times),
      TB: (o, p) => o[p],
      TC: Function.prototype.call.bind(DataView.prototype.setInt16),
      U: o => o,
      UB: x0 => x0.groups,
      UC: Function.prototype.call.bind(DataView.prototype.setUint16),
      V: o => {
        if (o === undefined || o === null) return 0;
        if (typeof o === 'boolean') return 1;
        return 2;
      },
      VB: () => new WeakMap(),
      VC: Function.prototype.call.bind(DataView.prototype.setUint8),
      W: x0 => x0.dotAll,
      WB: (x0,x1) => x0.postMessage(x1),
      WC: Function.prototype.call.bind(DataView.prototype.setInt8),
      X: x0 => x0.unicode,
      XB: x0 => x0.close(),
      XC: o => {
        if (o === null || o === undefined) return 0;
        if (o instanceof Int8Array) return 1;
        return 2;
      },
      Y: x0 => x0.ignoreCase,
      YB: s => new Date(s * 1000).getTimezoneOffset() * 60,
      YC: (o, start, length) => new Float64Array(o.buffer, o.byteOffset + start, length),
      Z: x0 => x0.multiline,
      ZB: Date.now,
      ZC: (o, start, length) => new Float32Array(o.buffer, o.byteOffset + start, length),
      a: (exn) => {
        if (exn instanceof Error) {
          return exn.stack;
        } else {
          return null;
        }
      },
      aB: (o, m, a) => o[m].apply(o, a),
      aC: (o, start, length) => new Uint32Array(o.buffer, o.byteOffset + start, length),
      b: (c) =>
      queueMicrotask(() => dartInstance.exports.$invokeCallback(c)),
      bB: x0 => new Array(x0),
      bC: (o, start, length) => new Int32Array(o.buffer, o.byteOffset + start, length),
      c: (map, o, v) => map.set(o, v),
      cB: o => [o],
      cC: (o, start, length) => new Uint16Array(o.buffer, o.byteOffset + start, length),
      d: (map, o) => map.get(o),
      dB: (o0, o1) => [o0, o1],
      dC: (o, start, length) => new Int16Array(o.buffer, o.byteOffset + start, length),
      e: x0 => x0.random(),
      eB: (o0, o1, o2) => [o0, o1, o2],
      eC: (o, start, length) => new Uint8ClampedArray(o.buffer, o.byteOffset + start, length),
      f: () => globalThis.Math,
      fB: (o0, o1, o2, o3) => [o0, o1, o2, o3],
      fC: (o, start, length) => new Uint8Array(o.buffer, o.byteOffset + start, length),
      g: (l, r) => l === r,
      gB: (x0,x1,x2) => { x0[x1] = x2 },
      gC: (o, start, length) => new Int8Array(o.buffer, o.byteOffset + start, length),
      h: s => s.toUpperCase(),
      hB: (o,s,v) => o[s] = v,
      hC: () => globalThis.self,
      i: Object.is,
      iB: () => Symbol("jsBoxedDartObjectProperty"),
      iC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      j: (x0,x1) => x0.test(x1),
      jB: () => ({}),
      jC: (x0,x1,x2) => x0.addEventListener(x1,x2),
      k: x0 => x0.pop(),
      kB: (o, p, v) => o[p] = v,
      kC: (ms, c) =>
      setTimeout(() => dartInstance.exports.$invokeCallback(c),ms),
      l: x0 => x0.flags,
      lB: () => [],
      lC: (o, offsetInBytes, lengthInBytes) => {
        var dst = new ArrayBuffer(lengthInBytes);
        new Uint8Array(dst).set(new Uint8Array(o, offsetInBytes, lengthInBytes));
        return new DataView(dst);
      },
      m: Function.prototype.call.bind(String.prototype.toLowerCase),
      mB: (a, i) => a.push(i),
      mC: (a, s, e) => a.slice(s, e),
      n: (x0,x1) => x0[x1],
      nB: b => !!b,
      nC: o => {
        const proto = Object.getPrototypeOf(o);
        return proto === Object.prototype || proto === null;
      },
      o: x0 => x0.length,
      oB: x0 => new Int8Array(x0),
      oC: o => Object.keys(o),
      p: () => {
        return typeof process != "undefined" &&
               Object.prototype.toString.call(process) == "[object process]" &&
               process.platform == "win32"
      },
      pB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI8ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      pC: x0 => x0.data,
      q: (s, p, i) => s.lastIndexOf(p, i),
      qB: x0 => new Uint8Array(x0),
      qC: (o, t) => typeof o === t,
      r: () => {
        // On browsers return `globalThis.location.href`
        if (globalThis.location != null) {
          return globalThis.location.href;
        }
        return null;
      },
      rB: x0 => new Uint8ClampedArray(x0),
      rC: (x0,x1,x2) => x0.postMessage(x1,x2),
      s: (o, p, r) => o.replace(p, () => r),
      sB: x0 => new Int16Array(x0),
      sC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      t: (string, token) => string.split(token),
      tB: x0 => new Uint16Array(x0),
      tC: (x0,x1,x2) => x0.removeEventListener(x1,x2),
      u: o => o instanceof Array,
      uB: x0 => new Int32Array(x0),
      uC: (wasmFunction,f) => finalizeWrapper(f, function(x0) { return wasmFunction(f,arguments.length,x0) }),
      v: (a, i) => a[i],
      vB: x0 => new Uint32Array(x0),
      vC: (x0,x1) => { x0.onmessage = x1 },
      w: a => a.length,
      wB: (jsArray, jsArrayOffset, wasmArray, wasmArrayOffset, length) => {
        const getValue = dartInstance.exports.$wasmI32ArrayGet;
        for (let i = 0; i < length; i++) {
          jsArray[jsArrayOffset + i] = getValue(wasmArray, wasmArrayOffset + i);
        }
      },
      wC: x0 => x0.ports,
      x: (o, p, r) => o.replaceAll(p, () => r),
      xB: x0 => new Float32Array(x0),
      y: s => s.trim(),
      yB: x0 => new Float64Array(x0),
      z: (o, p) => p in o,
      zB: x0 => new ArrayBuffer(x0),

    };

    const baseImports = {
      dart2wasm: dart2wasm,
      Math: Math,
      Date: Date,
      Object: Object,
      Array: Array,
      Reflect: Reflect,
      WebAssembly: {
        JSTag: WebAssembly.JSTag,
      },
      "": new Proxy({}, { get(_, prop) { return prop; } }),

    };

    

    dartInstance = await WebAssembly.instantiate(this.module, {
      ...baseImports,
      ...additionalImports,
      
    });

    return new InstantiatedApp(this, dartInstance);
  }
}

class InstantiatedApp {
  constructor(compiledApp, instantiatedModule) {
    this.compiledApp = compiledApp;
    this.instantiatedModule = instantiatedModule;
  }

  // Call the main function with the given arguments.
  invokeMain(...args) {
    this.instantiatedModule.exports.$invokeMain(args);
  }
}
