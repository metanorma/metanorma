# frozen_string_literal: true

require "digest"

module Metanorma
  module Document
    class SiteModel < Lutaml::Model::Serializable
      # Serializes a SiteModel as a multipage static site: one pre-rendered
      # HTML document per route at the route's static file path, sharing
      # navigation, breadcrumb, link and asset data with the SPA bundle.
      # Also emits shared assets, sitemap, robots and the not-found page.
      class StaticSerializer
        KIND = "site-static"
        SHARED_STYLESHEET = "assets/site.css"
        CONTENT_SCRIPT_PATH = "assets/site-content.js"
        SEARCH_INDEX_PATH = "assets/search-index.json"
        MANIFEST_PATH = "asset-manifest.json"
        SITEMAP_PATH = "sitemap.xml"
        ROBOTS_PATH = "robots.txt"
        INDEX_PATH = "index.html"
        DOCUMENT_TYPES = {
          "application-note" => {
            short: "AN", label: "Application Note",
            plural: "Application Notes"
          },
          "best-practice-guide" => {
            short: "BPG", label: "Best Practice Guide",
            plural: "Best Practice Guides"
          },
          "technical-note" => {
            short: "TN", label: "Technical Note",
            plural: "Technical Notes"
          },
          "specification" => {
            short: "SPEC", label: "Specification",
            plural: "Specifications"
          },
          "international-standard" => {
            short: "IS", label: "International Standard",
            plural: "International Standards"
          },
          "technical-report" => {
            short: "TR", label: "Technical Report",
            plural: "Technical Reports"
          },
        }.freeze

        NAV_SCRIPT = <<~'JS'
          (function(){
            function normalize(value){
              return String(value||'').toLowerCase()
                .normalize('NFD').replace(/[\u0300-\u036f]/g,'');
            }
            function ownRow(item){
              var row=item.querySelector(':scope > .nav-row');
              if(row) return row;
              return item.querySelector(':scope > details.nav-branch > .nav-summary');
            }
            function setupFilter(input){
              var root=input.closest('.site-toc');
              if(!root) return;
              var tree=root.querySelector('.site-nav');
              if(!tree) return;
              var items=Array.prototype.slice.call(tree.querySelectorAll('.nav-item'));
              var labels=Array.prototype.slice.call(tree.querySelectorAll('.nav-group-label'));
              var counter=root.querySelector('[data-toc-count]');
              var empty=root.querySelector('[data-toc-empty]');
              var total=counter?counter.textContent:'';
              var originalOpen=new Map();
              tree.querySelectorAll('details.nav-branch').forEach(function(details){
                originalOpen.set(details,details.hasAttribute('open'));
              });
              function apply(){
                var q=normalize(input.value).trim();
                var visible=new Set();
                items.forEach(function(item){
                  if(!q) return;
                  var row=ownRow(item);
                  var text=normalize(item.getAttribute('data-toc-search')||
                    (row?row.textContent:''));
                  if(text.indexOf(q)===-1) return;
                  var node=item;
                  while(node){
                    visible.add(node);
                    var parent=node.parentElement;
                    node=parent?parent.closest('.nav-item'):null;
                  }
                  item.querySelectorAll('.nav-item').forEach(function(child){
                    visible.add(child);
                  });
                });
                items.forEach(function(item){
                  var show=!q||visible.has(item);
                  item.hidden=!show;
                  var details=item.querySelector(':scope > details.nav-branch');
                  if(details){
                    if(q) details.open=show;
                    else details.open=originalOpen.get(details)!==false;
                  }
                });
                labels.forEach(function(label){
                  if(!q){label.hidden=false;return;}
                  var show=false;
                  var sibling=label.nextElementSibling;
                  while(sibling&&!sibling.classList.contains('nav-group-label')){
                    if(sibling.classList.contains('nav-item')&&!sibling.hidden){
                      show=true;break;
                    }
                    sibling=sibling.nextElementSibling;
                  }
                  label.hidden=!show;
                });
                if(counter){
                  if(q){
                    var matches=0;
                    items.forEach(function(item){
                      if(item.hidden) return;
                      var row=ownRow(item);
                      if(row&&row.querySelector('a.nav-link')) matches+=1;
                    });
                    counter.textContent=matches+(matches===1?' match':' matches');
                  }else{
                    counter.textContent=total;
                  }
                }
                if(empty){
                  empty.hidden=!(q&&items.every(function(item){
                    return item.hidden;
                  }));
                }
              }
              input.addEventListener('input',apply);
              input.addEventListener('search',apply);
            }
            document.querySelectorAll('[data-toc-filter]').forEach(setupFilter);
            var current=document.querySelector('.site-nav a[aria-current="page"]');
            if(current&&typeof current.scrollIntoView==='function'){
              try{current.scrollIntoView({block:'nearest'});}catch(e){}
            }
            function setupOnThisPage(){
              var links=Array.prototype.slice.call(document.querySelectorAll(
                '.on-this-page .otp-link, .on-this-page-inline .otp-link'));
              if(!links.length) return;
              var header=document.querySelector('.site-header');
              var entries=[];
              links.forEach(function(link){
                var href=link.getAttribute('href')||'';
                if(href.charAt(0)!=='#') return;
                var id=href.slice(1);
                try{id=decodeURIComponent(id);}catch(e){}
                var target=document.getElementById(id);
                if(!target) return;
                entries.push({
                  link:link,
                  item:link.closest('.otp-item'),
                  target:target,
                  id:id
                });
              });
              if(!entries.length) return;
              var rootStyle=getComputedStyle(document.documentElement);
              var scrollPadding=parseFloat(rootStyle.scrollPaddingTop);
              var scrollMargin=parseFloat(
                getComputedStyle(entries[0].target).scrollMarginTop);
              function update(){
                var fallback=(header?header.getBoundingClientRect().height:64)+28;
                var offset=fallback;
                if(isFinite(scrollPadding)&&isFinite(scrollMargin)){
                  offset=Math.max(fallback,scrollPadding+scrollMargin+12);
                }
                var activeId=null;
                entries.forEach(function(entry){
                  if(entry.target.getBoundingClientRect().top<=offset){
                    activeId=entry.id;
                  }
                });
                if(activeId===null&&window.scrollY<=4){
                  activeId=entries[0].id;
                }
                entries.forEach(function(entry){
                  var on=entry.id===activeId;
                  if(entry.item){
                    entry.item.classList.toggle('is-active',on);
                  }
                  if(on){
                    entry.link.setAttribute('aria-current','location');
                  }else{
                    entry.link.removeAttribute('aria-current');
                  }
                });
              }
              links.forEach(function(link){
                link.addEventListener('click',function(event){
                  var href=link.getAttribute('href')||'';
                  if(href.charAt(0)!=='#') return;
                  var id=href.slice(1);
                  try{id=decodeURIComponent(id);}catch(e){}
                  var target=document.getElementById(id);
                  if(!target) return;
                  event.preventDefault();
                  var details=link.closest('details');
                  if(details) details.open=false;
                  var reduce=window.matchMedia&&
                    window.matchMedia('(prefers-reduced-motion: reduce)').matches;
                  target.scrollIntoView({
                    behavior:reduce?'auto':'smooth',
                    block:'start'
                  });
                  if(window.history&&window.history.pushState){
                    window.history.pushState(null,'','#'+encodeURIComponent(id));
                  }
                  update();
                });
              });
              var raf=0;
              window.addEventListener('scroll',function(){
                if(raf) return;
                raf=window.requestAnimationFrame(function(){
                  raf=0;
                  update();
                });
              },{passive:true});
              window.addEventListener('hashchange',update);
              update();
            }
            setupOnThisPage();
          })();
        JS

        STYLESHEET = <<~CSS
          :root {
            color-scheme: light;
            --site-shell-accent: var(--site-accent, #1d5bd8);
            --site-shell-accent-soft: var(--site-accent-soft, #eef2fb);
            --site-shell-bg: var(--site-bg, #f6f8fa);
            --site-shell-surface: var(--site-surface, #ffffff);
            --site-shell-surface-alt: var(--site-surface-2, #f1f5f8);
            --site-shell-border: var(--site-border, #dbe3ea);
            --site-shell-border-strong: var(--site-border-strong, #c2ceda);
            --site-shell-text: var(--site-text, #24313f);
            --site-shell-heading: var(--site-text-heading, #101c2a);
            --site-shell-muted: var(--site-text-muted, #5c6b7b);
            --site-shell-radius: 12px;
            --site-shell-shadow: 0 1px 2px rgba(16, 24, 40, 0.05),
              0 10px 28px rgba(16, 24, 40, 0.06);
            --site-shell-max: 76rem;
          }
          *,
          *::before,
          *::after { box-sizing: border-box; }
          html { scroll-behavior: smooth; -webkit-text-size-adjust: 100%; }
          body {
            margin: 0;
            background: var(--site-shell-bg);
            color: var(--site-shell-text);
            font-family: var(--site-font-body, system-ui, sans-serif);
            font-size: 16px;
            line-height: 1.6;
            -webkit-font-smoothing: antialiased;
          }
          img, svg { max-width: 100%; }
          .skip-link {
            position: fixed;
            top: -100px;
            left: 0.75rem;
            z-index: 120;
            padding: 0.55rem 0.9rem;
            border-radius: 0 0 10px 10px;
            background: var(--site-accent, #1d5bd8);
            color: #fff;
            font-size: 0.85rem;
            font-weight: 650;
            text-decoration: none;
            box-shadow: var(--site-shell-shadow);
          }
          .skip-link:focus { top: 0; }
          .site-header {
            position: sticky;
            top: 0;
            z-index: 40;
            display: flex;
            align-items: center;
            gap: 0.75rem;
            min-height: 3.65rem;
            padding: 0 1.25rem;
            background: var(--site-topbar-bg, rgba(255, 255, 255, 0.9));
            color: var(--site-topbar-text, var(--site-shell-heading));
            border-bottom: 1px solid var(--site-topbar-border, var(--site-shell-border));
            backdrop-filter: saturate(180%) blur(12px);
          }
          .site-name {
            display: inline-flex;
            align-items: center;
            gap: 0.6rem;
            min-width: 0;
            color: inherit;
            font-size: 1.05rem;
            font-weight: 700;
            letter-spacing: -0.01em;
            text-decoration: none;
            border-radius: 8px;
          }
          .site-name:hover { color: inherit; opacity: 0.92; }
          .site-name:focus-visible {
            outline: 2px solid var(--site-topbar-focus, var(--site-accent));
            outline-offset: 4px;
          }
          .site-name-text { display: flex; flex-direction: column; min-width: 0; }
          .site-name-label {
            font-size: 0.95rem;
            font-weight: 700;
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
          }
          .site-tagline {
            font-size: 0.68rem;
            font-weight: 500;
            color: var(--site-topbar-muted, var(--site-shell-muted));
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
          }
          .site-brand-mark {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            width: 30px;
            height: 30px;
            flex: none;
            border-radius: 8px;
            background: color-mix(in srgb, currentColor 14%, transparent);
          }
          .site-brand-mark svg {
            width: 19px;
            height: 19px;
            fill: none;
            stroke: currentColor;
            stroke-width: 1.6;
            stroke-linecap: round;
            stroke-linejoin: round;
          }
          .site-header-actions {
            display: flex;
            align-items: center;
            gap: 0.4rem;
            margin-left: auto;
          }
          .site-action {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            min-height: 34px;
            padding: 0.3rem 0.65rem;
            border: 1px solid var(--site-topbar-border, var(--site-shell-border));
            border-radius: 8px;
            background: var(--site-topbar-control-bg, var(--site-shell-surface));
            color: var(--site-topbar-muted, var(--site-shell-muted));
            font: inherit;
            font-size: 0.78rem;
            font-weight: 600;
            cursor: pointer;
          }
          .site-action:hover {
            color: var(--site-topbar-text, var(--site-shell-text));
            border-color: var(--site-shell-border-strong);
            background: var(--site-topbar-hover, var(--site-shell-surface-alt));
          }
          .site-action:focus-visible {
            outline: 2px solid var(--site-topbar-focus, var(--site-accent));
            outline-offset: 2px;
          }
          @media (max-width: 900px) {
            .site-tagline { display: none; }
          }
          @media (max-width: 640px) {
            .site-action { min-height: 44px; padding: 0.4rem 0.6rem; }
            .site-action-label { display: none; }
            .site-name-label { max-width: 9rem; }
          }
          .site-search-overlay {
            position: fixed;
            inset: 0;
            z-index: 100;
            display: flex;
            align-items: flex-start;
            justify-content: center;
            padding: clamp(1rem, 6vh, 4rem) 1rem;
            background: rgba(15, 23, 42, 0.45);
          }
          .site-search-overlay[hidden] { display: none; }
          .site-search-dialog {
            width: min(44rem, 100%);
            max-height: min(80vh, 46rem);
            overflow: auto;
            padding: 0.9rem;
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            background: var(--site-shell-surface);
            color: var(--site-shell-text);
            box-shadow: var(--site-shell-shadow);
          }
          .site-search-row { display: flex; align-items: center; gap: 0.5rem; }
          .site-search-input {
            flex: 1 1 auto;
            min-width: 0;
            min-height: 44px;
            padding: 0.55rem 0.75rem;
            border: 1px solid var(--site-shell-border-strong);
            border-radius: 9px;
            background: var(--site-shell-surface);
            color: var(--site-shell-text);
            font: inherit;
            font-size: 16px;
          }
          .site-search-input:focus-visible {
            outline: 2px solid var(--site-shell-accent);
            outline-offset: 2px;
          }
          .site-search-status {
            margin: 0.65rem 0.25rem 0.35rem;
            color: var(--site-shell-muted);
            font-size: 0.78rem;
          }
          .site-search-results {
            list-style: none;
            margin: 0;
            padding: 0;
            display: flex;
            flex-direction: column;
            gap: 0.25rem;
          }
          .site-search-result {
            display: block;
            padding: 0.6rem 0.7rem;
            border-radius: 9px;
            text-decoration: none;
            color: var(--site-shell-text);
          }
          .site-search-result:hover,
          .site-search-result:focus-visible {
            background: var(--site-shell-surface-alt);
            outline: none;
          }
          .site-search-result-title { display: block; font-weight: 650; }
          .site-search-result-meta {
            display: block;
            margin-top: 0.15rem;
            color: var(--site-shell-muted);
            font-size: 0.76rem;
          }
          .site-logo {
            width: auto;
            height: 2rem;
            max-width: 11rem;
            object-fit: contain;
            display: block;
          }
          .site-layout {
            max-width: var(--site-shell-max);
            margin: 0 auto;
            display: grid;
            grid-template-columns: minmax(14rem, 19rem) minmax(0, 1fr);
            gap: 2rem;
            align-items: start;
            padding: 2rem 1.25rem 3.5rem;
          }
          .site-layout.has-toc {
            max-width: 84rem;
            grid-template-columns:
              minmax(13rem, 18rem) minmax(0, 1fr) minmax(11rem, 14rem);
            gap: 1.75rem;
          }
          .on-this-page {
            display: none;
            position: sticky;
            top: 5.25rem;
            align-self: start;
            max-height: calc(100vh - 6.5rem);
            overflow-y: auto;
            min-width: 0;
          }
          .on-this-page-inner {
            border-left: 1px solid var(--site-shell-border);
            padding-left: 1rem;
          }
          .otp-title {
            margin: 0 0 0.65rem;
            font-size: 0.68rem;
            font-weight: 700;
            text-transform: uppercase;
            letter-spacing: 0.09em;
            color: var(--site-shell-muted);
          }
          .otp-list {
            list-style: none;
            margin: 0;
            padding: 0;
            display: flex;
            flex-direction: column;
            gap: 0.1rem;
          }
          .otp-link {
            display: block;
            padding: 0.25rem 0.35rem 0.25rem 0.55rem;
            border-left: 2px solid transparent;
            margin-left: -1.1rem;
            font-size: 0.78rem;
            line-height: 1.4;
            color: var(--site-shell-muted);
            text-decoration: none;
            border-radius: 0 5px 5px 0;
          }
          .otp-link:hover { color: var(--site-shell-text); }
          .otp-link:focus-visible {
            outline: 2px solid var(--site-shell-accent);
            outline-offset: 1px;
          }
          .otp-level-3 .otp-link {
            padding-left: 1.25rem;
            font-size: 0.75rem;
          }
          .otp-item.is-active .otp-link {
            color: var(--site-shell-accent);
            border-left-color: var(--site-shell-accent);
            font-weight: 600;
          }
          .on-this-page-inline {
            margin: 0 0 1.25rem;
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            background: var(--site-shell-surface);
          }
          .otp-inline-summary {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 0.75rem;
            padding: 0.65rem 0.85rem;
            cursor: pointer;
            list-style: none;
            color: var(--site-shell-heading);
          }
          .otp-inline-summary::-webkit-details-marker { display: none; }
          .otp-inline-summary::after {
            content: "\\25B8";
            flex: none;
            color: var(--site-shell-accent);
            font-size: 0.85rem;
            transition: transform 0.15s ease;
          }
          .on-this-page-inline[open] .otp-inline-summary::after {
            transform: rotate(90deg);
          }
          .otp-inline-summary .otp-title { margin: 0; }
          .otp-inline-count {
            margin-left: auto;
            padding: 0.05rem 0.4rem;
            border-radius: 999px;
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-muted);
            font-size: 0.65rem;
            font-weight: 600;
            font-variant-numeric: tabular-nums;
          }
          .on-this-page-inline .otp-list {
            padding: 0.5rem 0.85rem 0.75rem;
            border-top: 1px solid var(--site-shell-border);
          }
          .on-this-page-inline .otp-link {
            margin-left: 0;
            padding-left: 0.6rem;
          }
          @media (min-width: 1200px) {
            .on-this-page { display: block; }
            .on-this-page-inline { display: none; }
          }
          @media (max-width: 1199px) {
            .site-layout.has-toc {
              max-width: var(--site-shell-max);
              grid-template-columns: minmax(14rem, 19rem) minmax(0, 1fr);
              gap: 2rem;
            }
          }
          .site-toc {
            background: var(--site-shell-surface);
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            box-shadow: 0 1px 2px rgba(16, 24, 40, 0.04);
            overflow: hidden;
          }
          .site-toc-head {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 0.5rem;
            padding: 0.85rem 0.9rem 0.55rem;
          }
          .site-toc-eyebrow {
            margin: 0;
            font-size: 0.68rem;
            font-weight: 700;
            letter-spacing: 0.09em;
            text-transform: uppercase;
            color: var(--site-shell-muted);
          }
          .site-toc-count {
            padding: 0.1rem 0.45rem;
            border: 1px solid var(--site-shell-border);
            border-radius: 999px;
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-muted);
            font-size: 0.66rem;
            font-weight: 600;
            font-variant-numeric: tabular-nums;
            white-space: nowrap;
          }
          .site-toc-filter { position: relative; padding: 0 0.75rem 0.65rem; }
          .site-toc-filter-icon {
            position: absolute;
            top: 1rem;
            left: 1.15rem;
            width: 14px;
            height: 14px;
            margin-top: -7px;
            fill: none;
            stroke: var(--site-shell-muted);
            stroke-width: 2;
            stroke-linecap: round;
            pointer-events: none;
          }
          .site-toc-input {
            width: 100%;
            height: 2rem;
            padding: 0 0.65rem 0 2rem;
            border: 1px solid var(--site-shell-border);
            border-radius: 8px;
            background: var(--site-shell-surface);
            color: var(--site-shell-text);
            font: inherit;
            font-size: 0.78rem;
          }
          .site-toc-input::placeholder { color: var(--site-shell-muted); }
          .site-toc-input:focus-visible {
            outline: 2px solid var(--site-shell-accent);
            outline-offset: 1px;
          }
          .site-toc-empty {
            margin: 0;
            padding: 0.5rem 0.85rem 1rem;
            color: var(--site-shell-muted);
            font-size: 0.8rem;
          }
          .site-nav {
            max-height: calc(100vh - 14rem);
            overflow: auto;
            padding: 0.1rem 0.55rem 0.85rem 0.6rem;
            font-size: 0.84rem;
          }
          .site-nav .nav-tree,
          .site-nav .nav-children {
            list-style: none;
            margin: 0;
            padding: 0;
          }
          .site-nav .nav-children {
            margin: 0.05rem 0 0.15rem;
            padding-left: 0.55rem;
            border-left: 1px solid var(--site-shell-border);
          }
          .site-nav .nav-item { margin: 0; }
          .site-nav .nav-row {
            display: flex;
            align-items: flex-start;
            gap: 0.15rem;
            border-radius: 8px;
            transition: background-color 0.12s ease;
          }
          .site-nav .nav-row:hover { background: var(--site-shell-surface-alt); }
          .site-nav .nav-summary { cursor: pointer; list-style: none; }
          .site-nav .nav-summary::-webkit-details-marker { display: none; }
          .site-nav .nav-chevron {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            flex: none;
            width: 22px;
            height: 24px;
            margin-top: 0.1rem;
            color: var(--site-shell-muted);
          }
          .site-nav .nav-chevron svg {
            width: 13px;
            height: 13px;
            fill: none;
            stroke: currentColor;
            stroke-width: 2;
            stroke-linecap: round;
            stroke-linejoin: round;
            transition: transform 0.16s ease;
          }
          .site-nav .nav-branch[open] > .nav-summary .nav-chevron svg {
            transform: rotate(90deg);
          }
          .site-nav .nav-spacer {
            display: inline-block;
            flex: none;
            width: 22px;
          }
          .site-nav .nav-link {
            flex: 1;
            min-width: 0;
            display: flex;
            align-items: flex-start;
            gap: 0.4rem;
            padding: 0.36rem 0.45rem;
            border-radius: 8px;
            color: var(--site-shell-text);
            line-height: 1.32;
            text-decoration: none;
            transition: background-color 0.12s ease, color 0.12s ease;
          }
          .site-nav .nav-link-static { cursor: default; }
          .site-nav .nav-link:hover { color: var(--site-shell-accent); }
          .site-nav .nav-link:focus-visible {
            outline: 2px solid var(--site-shell-accent);
            outline-offset: 1px;
          }
          .site-nav .nav-badge {
            flex: none;
            display: inline-flex;
            align-items: center;
            justify-content: center;
            min-width: 2rem;
            margin-top: 0.05rem;
            padding: 0.1rem 0.28rem;
            border-radius: 5px;
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-muted);
            font-family: var(--site-font-mono, "Source Code Pro", ui-monospace, monospace);
            font-size: 0.58rem;
            font-weight: 750;
            letter-spacing: 0.04em;
            line-height: 1.35;
            white-space: nowrap;
          }
          .site-nav .nav-badge-num {
            min-width: 2.05rem;
            border: 1px solid var(--site-shell-border);
            background: transparent;
          }
          .site-nav .nav-link-body {
            flex: 1;
            min-width: 0;
            display: flex;
            flex-direction: column;
            gap: 0.14rem;
          }
          .site-nav .nav-link-text {
            font-size: 0.8rem;
            line-height: 1.32;
            overflow-wrap: anywhere;
          }
          .site-nav .nav-meta {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            gap: 0.26rem;
            color: var(--site-shell-muted);
            font-size: 0.62rem;
            line-height: 1.3;
            font-variant-numeric: tabular-nums;
          }
          .site-nav .nav-meta-sep { opacity: 0.45; }
          .site-nav .nav-status::before {
            content: "";
            display: inline-block;
            width: 0.42rem;
            height: 0.42rem;
            margin-right: 0.22rem;
            border-radius: 50%;
            background: currentColor;
            opacity: 0.75;
            vertical-align: 0.02em;
          }
          .site-nav .nav-count {
            flex: none;
            align-self: flex-start;
            margin-top: 0.16rem;
            padding: 0.05rem 0.35rem;
            border: 1px solid var(--site-shell-border);
            border-radius: 999px;
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-muted);
            font-size: 0.6rem;
            font-weight: 650;
            font-variant-numeric: tabular-nums;
          }
          .site-nav .nav-kind {
            flex: none;
            align-self: flex-start;
            margin-top: 0.18rem;
            color: var(--site-shell-muted);
            font-size: 0.58rem;
            font-weight: 700;
            letter-spacing: 0.07em;
            text-transform: uppercase;
            opacity: 0.75;
          }
          .site-nav .nav-group-label {
            display: flex;
            align-items: center;
            gap: 0.35rem;
            margin: 0.55rem 0.45rem 0.18rem;
            padding-top: 0.45rem;
            border-top: 1px dashed var(--site-shell-border);
            color: var(--site-shell-muted);
            font-size: 0.62rem;
            font-weight: 700;
            letter-spacing: 0.09em;
            text-transform: uppercase;
          }
          .site-nav .nav-children > .nav-group-label:first-child {
            margin-top: 0.15rem;
            padding-top: 0;
            border-top: 0;
          }
          .site-nav .nav-group-count {
            margin-left: auto;
            font-size: 0.58rem;
            font-weight: 650;
            letter-spacing: 0;
            opacity: 0.7;
          }
          .site-nav .nav-link[aria-current="page"] {
            background: var(--site-shell-accent-soft);
            color: var(--site-shell-accent);
            font-weight: 650;
          }
          .site-nav .nav-link[aria-current="page"] .nav-link-text {
            font-weight: 650;
          }
          .site-nav .is-active-trail > .nav-row > .nav-link .nav-link-text,
          .site-nav .is-active-trail > .nav-branch > .nav-summary > .nav-row > .nav-link .nav-link-text {
            color: var(--site-shell-accent);
            font-weight: 600;
          }
          @media (prefers-color-scheme: dark) {
            .site-nav .nav-badge {
              background: rgba(255, 255, 255, 0.08);
            }
          }
          .site-nav [hidden] { display: none !important; }
          main { min-width: 0; }
          .breadcrumb ol {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            gap: 0.4rem;
            margin: 0 0 1rem;
            padding: 0;
            list-style: none;
            color: var(--site-shell-muted);
            font-size: 0.82rem;
          }
          .breadcrumb li + li::before {
            content: "/";
            margin-right: 0.4rem;
            color: var(--site-shell-border-strong);
          }
          .site-entry {
            background: var(--site-shell-surface);
            border: 1px solid var(--site-shell-border);
            border-top: 3px solid var(--site-shell-accent);
            border-radius: 16px;
            box-shadow: var(--site-shell-shadow);
            padding: 2rem 2.25rem;
          }
          .entry-title {
            margin: 0 0 0.9rem;
            color: var(--site-shell-heading);
            font-size: clamp(1.55rem, 2.6vw, 2.1rem);
            font-weight: 750;
            line-height: 1.16;
            letter-spacing: -0.02em;
          }
          .entry-numbering {
            display: inline-flex;
            align-items: center;
            margin-right: 0.5rem;
            padding: 0.16rem 0.5rem;
            border-radius: 6px;
            background: var(--site-shell-accent-soft);
            color: var(--site-shell-accent);
            font-family: var(--site-font-mono, ui-monospace, monospace);
            font-size: 0.78rem;
            font-weight: 650;
            letter-spacing: 0.02em;
            vertical-align: 0.1em;
          }
          .entry-description {
            margin: -0.25rem 0 1.25rem;
            color: var(--site-shell-muted);
            font-size: 1.05rem;
          }
          .entry-content { margin-top: 1.5rem; }
          .entry-links {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(16rem, 1fr));
            gap: 0.65rem;
            margin: 1.5rem 0 0;
            padding: 0;
            list-style: none;
          }
          .entry-links li { margin: 0; }
          .entry-links a {
            display: flex;
            align-items: center;
            justify-content: space-between;
            gap: 0.75rem;
            padding: 0.8rem 0.95rem;
            border: 1px solid var(--site-shell-border);
            border-radius: 10px;
            background: var(--site-shell-surface);
            color: var(--site-shell-heading);
            font-size: 0.93rem;
            font-weight: 600;
            line-height: 1.35;
            text-decoration: none;
            transition: border-color 0.12s ease, background-color 0.12s ease,
              transform 0.12s ease;
          }
          .entry-links a::after {
            content: "\\2192";
            flex: none;
            color: var(--site-shell-accent);
            font-size: 0.95rem;
          }
          .entry-links a:hover {
            border-color: var(--site-shell-accent);
            background: var(--site-shell-surface-alt);
            transform: translateY(-1px);
          }
          .prev-next {
            display: flex;
            flex-wrap: wrap;
            justify-content: space-between;
            gap: 0.8rem;
            margin-top: 1.4rem;
          }
          .prev-next a {
            display: inline-flex;
            align-items: center;
            gap: 0.45rem;
            max-width: 48%;
            padding: 0.75rem 0.95rem;
            border: 1px solid var(--site-shell-border);
            border-radius: var(--site-shell-radius);
            background: var(--site-shell-surface);
            color: var(--site-shell-heading);
            font-size: 0.88rem;
            font-weight: 600;
            text-decoration: none;
            box-shadow: 0 1px 2px rgba(16, 24, 40, 0.04);
          }
          .prev-next a:hover { border-color: var(--site-shell-accent); }
          .prev-next a[rel="prev"]::before { content: "\\2190"; color: var(--site-shell-accent); }
          .prev-next a[rel="next"] { margin-left: auto; }
          .prev-next a[rel="next"]::after { content: "\\2192"; color: var(--site-shell-accent); }
          .prev-next-dir {
            display: block;
            font-size: 0.66rem;
            font-weight: 700;
            letter-spacing: 0.07em;
            text-transform: uppercase;
            color: var(--site-shell-muted);
          }
          .prev-next-name { display: block; overflow-wrap: anywhere; }
          .prev-next a { flex-wrap: wrap; }
          .prev-next a[rel="next"] .prev-next-name { text-align: right; }
          .site-footer {
            max-width: var(--site-shell-max);
            margin: 0 auto;
            padding: 1.25rem 1.5rem 2.5rem;
            border-top: 1px solid var(--site-shell-border);
            color: var(--site-shell-muted);
            font-size: 0.82rem;
          }
          .site-footer p { margin: 0.2rem 0; }
          .footer-site { font-weight: 700; color: var(--site-shell-text); font-size: 0.85rem; }
          .footer-site a { color: inherit; text-decoration: none; }
          .footer-site a:hover { color: var(--site-shell-accent); text-decoration: underline; }
          .footer-publisher { font-size: 0.75rem; }
          .footer-description { max-width: 60ch; line-height: 1.55; }
          .entry-chips {
            display: flex;
            flex-wrap: wrap;
            align-items: center;
            gap: 0.45rem;
            margin: 0 0 0.6rem;
          }
          .entry-chip {
            display: inline-flex;
            align-items: center;
            gap: 0.3rem;
            padding: 0.16rem 0.55rem;
            border-radius: 999px;
            border: 1px solid var(--site-shell-border);
            background: var(--site-shell-surface-alt);
            color: var(--site-shell-muted);
            font-size: 0.66rem;
            font-weight: 700;
            letter-spacing: 0.07em;
            text-transform: uppercase;
            white-space: nowrap;
          }
          .entry-chip-doctype,
          .entry-chip-status {
            border-color: transparent;
            background: var(--site-shell-accent-soft);
            color: var(--site-shell-accent);
          }
          .entry-chip-numbering {
            font-family: var(--site-font-mono, ui-monospace, monospace);
            letter-spacing: 0.02em;
            text-transform: none;
            background: transparent;
          }
          .site-nav-panel {
            align-self: start;
            position: sticky;
            top: 5.25rem;
            min-width: 0;
          }
          .site-nav-panel > summary {
            display: none;
          }
          .site-nav-panel > .site-toc {
            display: block;
          }
          @media (max-width: 900px) {
            .site-nav-panel {
              position: static;
              top: auto;
            }
            .site-nav-panel > summary {
              display: flex;
              align-items: center;
              gap: 0.5rem;
              padding: 0.75rem 0.9rem;
              background: var(--site-shell-surface);
              border: 1px solid var(--site-shell-border);
              border-radius: var(--site-shell-radius);
              color: var(--site-shell-heading);
              cursor: pointer;
              font-weight: 650;
              list-style: none;
            }
            .site-nav-panel > summary::-webkit-details-marker { display: none; }
            .site-nav-panel > summary::before {
              content: "\\25B8";
              color: var(--site-shell-accent);
            }
            .site-nav-panel[open] > summary::before { content: "\\25BE"; }
            .site-nav-panel:not([open]) > .site-toc {
              display: none;
            }
            .site-nav-panel[open] > .site-toc {
              margin-top: 0.65rem;
            }

            .site-layout,
            .site-layout.has-toc {
              grid-template-columns: minmax(0, 1fr);
              gap: 1rem;
              padding: 1rem 0.9rem 2.5rem;
            }
            .site-nav {
              max-height: none;
            }
            .site-entry { padding: 1.35rem 1.15rem; }
            .prev-next a { max-width: 100%; }
            .entry-links { grid-template-columns: minmax(0, 1fr); }
          }
        CSS

        def initialize(model,
                       runtime_schema_version: SiteBundle::SCHEMA_VERSION,
                       runtime_contract_version: SiteBundle::CONTRACT_VERSION,
                       asset_files: nil, slice: nil)
          @model = model
          @runtime_schema_version = runtime_schema_version
          @runtime_contract_version = runtime_contract_version
          @supplied_asset_inputs = asset_files || {}
          @slice = slice
        end

        # Validate the model and return the diagnostics an emit/write would
        # report, without rendering any file (pipeline validation stage).
        def check
          diagnostics = validation_diagnostics
          EmitResult.new(files: [], diagnostics: diagnostics)
        end

        def emit
          diagnostics = validation_diagnostics
          if diagnostics.any?(&:error?)
            return EmitResult.new(files: [], diagnostics: diagnostics)
          end

          files = []
          each_file { |file| files << file }
          EmitResult.new(files: files, diagnostics: diagnostics)
        end

        # Streaming write: render each file, write it immediately and drop
        # its content (route pages, assets, sitemap/robots/manifest,
        # redirects, 404, index redirect) instead of materializing the whole
        # site's files array. Returns an EmitResult carrying the diagnostics
        # and lightweight emitted-file metadata (paths/media types/checksums,
        # no content) so existing callers can inspect diagnostics and paths.
        def write(destination, slice: nil)
          diagnostics = validation_diagnostics
          if diagnostics.any?(&:error?)
            return EmitResult.new(files: [], diagnostics: diagnostics)
          end

          slice = normalize_slice(slice || @slice)
          root = File.expand_path(destination.to_s)
          metadata = []
          write_one = lambda do |file|
            FileWriter.write_file(file, root)
            metadata << EmittedFile.new(
              path: file.path, media_type: file.media_type,
              checksum: file.checksum,
            )
          end
          if slice
            each_slice_file(slice) { |file| write_one.call(file) }
          else
            each_file { |file| write_one.call(file) }
          end
          EmitResult.new(files: metadata, diagnostics: diagnostics)
        end

        private

        def validation_diagnostics
          diagnostics = collect_diagnostics
          diagnostics.concat(route_path_diagnostics)
          diagnostics
        end

        # -- diagnostics -------------------------------------------------

        def collect_diagnostics
          diagnostics = (@model.diagnostics || []).map { |finding| finding }
          @model.consistency_diagnostics.each do |finding|
            diagnostics << finding
          end
          compatibility = @model.compatibility_report(
            runtime_contract_version: @runtime_contract_version,
            runtime_schema_version: @runtime_schema_version,
          )
          compatibility.diagnostics.each do |finding|
            diagnostics << convert_diagnostic(finding)
          end
          diagnostics.concat(asset_diagnostics)
          dedupe_diagnostics(diagnostics)
        end

        def asset_diagnostics
          diagnostics = []
          emitted = emitted_asset_paths
          (@model.assets || []).each do |asset|
            next if emitted.include?(asset.path)

            diagnostics << asset_diagnostic(
              "missing_asset_file",
              "Asset '#{asset.path}' is not emitted by site-static; " \
              "supply it as an asset file",
              asset.path,
            )
          end
          @supplied_asset_inputs.each_key do |path|
            relative = path.to_s.sub(%r{\A/+}, "")
            next if FileWriter.safe?(relative)

            diagnostics << asset_diagnostic(
              "invalid_asset_path",
              "Asset path '#{path}' is not a safe relative path",
              path.to_s,
            )
          end
          diagnostics
        end

        def emitted_asset_paths
          paths = supplied_asset_files.map(&:path)
          paths.concat(profile_asset_files.map(&:path))
          paths << SHARED_STYLESHEET
          paths
        end

        def asset_diagnostic(code, message, subject)
          Collection::Diagnostic.new(
            code: code,
            severity: "warning",
            message: message,
            subject: subject.to_s,
            details: { "path" => subject.to_s },
          )
        end

        def route_path_diagnostics
          (@model.routes || []).filter_map do |route|
            next if FileWriter.safe?(route.file_path.to_s)

            Collection::Diagnostic.new(
              code: "invalid_route_file_path",
              severity: "error",
              message: "Route '#{route.path}' has unsafe file path " \
                       "'#{route.file_path}'",
              subject: route.path.to_s,
              details: { "path" => route.path.to_s,
                         "file_path" => route.file_path.to_s },
            )
          end
        end

        def convert_diagnostic(finding)
          Collection::Diagnostic.new(
            code: finding.code,
            severity: finding.severity,
            message: finding.message,
            subject: finding.field.to_s,
            details: {
              "field" => finding.field.to_s,
              "expected" => finding.expected,
              "actual" => finding.actual,
            },
          )
        end

        def dedupe_diagnostics(diagnostics)
          seen = {}
          diagnostics.each_with_object([]) do |finding, result|
            key = [finding.code, finding.subject, finding.message]
            next if seen[key]

            seen[key] = true
            result << finding
          end
        end

        # -- emitted files -----------------------------------------------

        # The emitted files in emit order, rendered lazily one at a time:
        # route pages first, then assets, sitemap/robots/manifest, redirect
        # stubs, 404 and the index redirect. Duplicate paths are skipped (the
        # first wins), matching the assembled EmitResult.
        def each_file
          return enum_for(:each_file) unless block_given?

          seen = {}
          emit = lambda do |file|
            path = file.path.to_s
            next if seen[path]

            seen[path] = true
            yield file
          end
          (@model.routes || []).each do |route|
            emit.call(RenderHelpers.file(route.file_path, render_route(route),
                                         "text/html"))
          end
          asset_files.each { |file| emit.call(file) }
          emit.call(RenderHelpers.file(SITEMAP_PATH,
                                       RenderHelpers.sitemap_xml(@model),
                                       "application/xml"))
          emit.call(RenderHelpers.file(ROBOTS_PATH,
                                       RenderHelpers.robots_txt(@model),
                                       "text/plain"))
          emit.call(RenderHelpers.file(MANIFEST_PATH, manifest_json,
                                       "application/json"))
          redirect_files.each { |file| emit.call(file) }
          emit.call(not_found_file)
          emit.call(index_redirect_file) if index_redirect_file?
          nil
        end

        # Slice-aware streaming write: only the route pages owned by this
        # shard's payload members and their per-payload assets, plus every
        # shared/global file. Routes with no payload-backed entry (home,
        # hub, navigation-only) are spread by a stable hash of the route
        # path so the shards' union covers them exactly once. Global files
        # come from the full model metadata, so their bytes are identical
        # in every shard.
        def each_slice_file(slice)
          return enum_for(:each_slice_file, slice) unless block_given?

          seen = {}
          emit = lambda do |file|
            path = file.path.to_s
            next if seen[path]

            seen[path] = true
            yield file
          end
          (@model.routes || []).each do |route|
            next unless slice_route?(route, slice)

            emit.call(RenderHelpers.file(route.file_path, render_route(route),
                                         "text/html"))
          end
          slice_asset_files(slice).each { |file| emit.call(file) }
          emit.call(RenderHelpers.file(SITEMAP_PATH,
                                       RenderHelpers.sitemap_xml(@model),
                                       "application/xml"))
          emit.call(RenderHelpers.file(ROBOTS_PATH,
                                       RenderHelpers.robots_txt(@model),
                                       "text/plain"))
          emit.call(RenderHelpers.file(MANIFEST_PATH, manifest_json(slice),
                                       "application/json"))
          redirect_files.each { |file| emit.call(file) }
          emit.call(not_found_file)
          emit.call(index_redirect_file) if index_redirect_file?
          nil
        end

        def normalize_slice(value)
          return nil if value.nil?

          hash = value.is_a?(Hash) ? value : value.to_h
          index = hash.key?(:index) ? hash[:index] : hash["index"]
          total = hash.key?(:total) ? hash[:total] : hash["total"]
          keys = slice_payload_keys_option(hash)
          index = Integer(index)
          total = Integer(total)
          raise ArgumentError, "slice total must be positive" unless total.positive?
          unless index >= 0 && index < total
            raise ArgumentError, "slice index out of range"
          end

          key_set = {}
          slice_key_list(keys).each do |key|
            base = payload_base(key)
            key_set[base] = true if base
          end
          { index: index, total: total, payload_keys: key_set }
        rescue NoMethodError, TypeError, ArgumentError => e
          raise ArgumentError, "invalid slice: #{e.message}"
        end

        def slice_payload_keys_option(hash)
          %i[payload_keys payloads slice_payloads].each do |key|
            return hash[key] if hash.key?(key)
          end
          %w[payload_keys payloads slice_payloads].each do |key|
            return hash[key] if hash.key?(key)
          end
          nil
        end

        def slice_key_list(keys)
          if keys.nil?
            []
          elsif keys.is_a?(Hash)
            keys.keys
          elsif keys.respond_to?(:to_a)
            keys.to_a
          else
            [keys]
          end
        end

        def slice_route?(route, slice)
          keys = route_payload_keys(route)
          if keys.empty?
            stable_hash(route.path) % slice[:total] == slice[:index]
          else
            keys.any? { |key| slice[:payload_keys].key?(key) }
          end
        end

        def route_payload_keys(route)
          @model.entries_for_route(route).filter_map do |entry|
            entry_payload_key(entry)
          end.uniq
        end

        def entry_payload_key(entry)
          return nil if entry.nil?

          key = payload_base(entry.payload_key)
          return key if key

          key = payload_base(entry.payload&.ref)
          return key if key

          Array(entry.ancestors).reverse_each do |ancestor_id|
            ancestor = @model.entry(ancestor_id)
            next if ancestor.nil?

            key = payload_base(ancestor.payload_key)
            return key if key

            key = payload_base(ancestor.payload&.ref)
            return key if key
          end
          nil
        end

        def payload_base(value)
          text = value.to_s
          text = text.split("#", 2).first if text.include?("#")
          text.empty? ? nil : text
        end

        def stable_hash(text)
          Digest::SHA256.hexdigest(text.to_s)[0, 16].to_i(16)
        end

        def slice_asset_files(slice)
          files = [RenderHelpers.file(SHARED_STYLESHEET,
                                      stylesheet_content, "text/css")]
          supplied_asset_files.each do |file|
            files << file if slice_asset_file?(file, slice)
          end
          files.concat(profile_asset_files)
          files.concat(content_script_files)
          if search_enabled?
            files << RenderHelpers.file(SEARCH_INDEX_PATH,
                                        search_index_json,
                                        "application/json")
          end
          files
        end

        def slice_asset_file?(file, slice)
          path = file.path.to_s
          return true unless content_asset_path?(path)

          slice_owned_asset_paths(slice).include?(path)
        end

        def content_asset_path?(path)
          path.start_with?("assets/content/")
        end

        def slice_owned_asset_paths(slice)
          @slice_asset_cache ||= {}
          cache_key = slice[:payload_keys].keys.sort
          @slice_asset_cache[cache_key] ||=
            compute_slice_owned_asset_paths(slice)
        end

        def compute_slice_owned_asset_paths(slice)
          slugs = slice[:payload_keys].keys.filter_map do |key|
            slug = Collection::Graph.slug(key)
            slug unless slug.empty?
          end
          paths = []
          (@model.assets || []).each do |asset|
            path = asset.path.to_s
            paths << path if content_asset_path?(path)
          end
          supplied_asset_files.each do |file|
            path = file.path.to_s
            paths << path if content_asset_path?(path)
          end
          (@model.embedded_files || {}).each_key do |path|
            text = path.to_s
            paths << text if content_asset_path?(text)
          end
          paths.uniq!
          referenced = slice_referenced_asset_paths(slice)
          paths.select do |path|
            referenced[path] || slice_asset_slug_match?(path, slugs)
          end
        end

        def slice_referenced_asset_paths(slice)
          found = {}
          (@model.view_entries || []).each do |entry|
            next unless slice_entry?(entry, slice)

            html = entry.content&.html.to_s
            next if html.empty?

            html.scan(%r{assets/content/[^"'\s<>()]+}) do |match|
              found[match] = true
            end
          end
          found
        end

        def slice_asset_slug_match?(path, slugs)
          rest = path.delete_prefix("assets/content/")
          slug = rest.split("/", 2).first.to_s
          slugs.include?(slug)
        end

        def slice_entry?(entry, slice)
          key = entry_payload_key(entry)
          !key.nil? && slice[:payload_keys].key?(key)
        end

        # static redirect stubs: a meta-refresh HTML file at the static path
        # of every SiteModel redirect source that is not already a route
        # page; the canonical href is the redirect target route path
        def redirect_files
          route_files = (@model.routes || []).map do |route|
            route.file_path.to_s
          end
          seen = {}
          files = Array(@model.redirects).filter_map do |redirect|
            file_path = redirect_file_path(redirect.from.to_s)
            next if file_path.empty? || file_path == INDEX_PATH
            next unless FileWriter.safe?(file_path)
            next if route_files.include?(file_path) || seen[file_path]

            target = redirect.to.to_s
            next if target.empty?

            seen[file_path] = true
            route = (@model.routes || []).find do |item|
              item.path.to_s == target
            end
            title = route&.title.to_s
            title = "Redirect" if title.empty?
            RenderHelpers.file(file_path, redirect_html(target, title),
                               "text/html")
          end
          files.concat(locale_selector_files(route_files, seen))
        end

        # M4 symbolic selector routes (latest / latest-prerelease): a static
        # redirect stub at the selector path targeting the concrete variant
        # route. Existing route pages and redirects win.
        def locale_selector_files(route_files, seen)
          routing = @model.locale_variants&.routing
          return [] if routing.nil?

          Array(routing.selectors).filter_map do |selector|
            from = locale_selector_path(selector.path)
            target = locale_selector_path(selector.target_path)
            next if from.empty? || target.empty?

            file_path = redirect_file_path(from)
            next if file_path.empty? || file_path == INDEX_PATH
            next unless FileWriter.safe?(file_path)
            next if route_files.include?(file_path) || seen[file_path]

            seen[file_path] = true
            route = (@model.routes || []).find do |item|
              item.path.to_s == target
            end
            title = route&.title.to_s
            title = "Redirect" if title.empty?
            RenderHelpers.file(file_path, redirect_html(target, title),
                               "text/html")
          end
        end

        def locale_selector_path(value)
          raw = value.to_s.strip
          return "" if raw.empty?

          base_path = @model.metadata&.base_path.to_s.sub(%r{/+\z}, "")
          if raw.start_with?("/")
            return raw if base_path.empty? || raw == base_path ||
              raw.start_with?("#{base_path}/")

            return "#{base_path}#{raw}"
          end
          base_path.empty? ? "/#{raw}" : "#{base_path}/#{raw}"
        end

        def redirect_file_path(from)
          meta = @model.metadata
          base_path = meta&.base_path.to_s.sub(%r{/+\z}, "")
          path = from.to_s
          if !base_path.empty? && path.start_with?("#{base_path}/")
            path = path.delete_prefix(base_path)
          elsif path == base_path
            return ""
          end
          path = path.sub(%r{\A/+}, "")
          return "" if path.empty?

          path = "#{path}index.html" if path.end_with?("/")
          path
        end

        def redirect_html(target, title)
          meta = @model.metadata
          html = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta&.language || 'en')}\" " \
            "dir=\"#{esc(meta&.direction || 'ltr')}\">",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta http-equiv=\"refresh\" " \
            "content=\"0; url=#{esc(target)}\">",
            "  <link rel=\"canonical\" href=\"#{esc(target)}\">",
            "  <title>#{esc(title)}</title>",
            "</head>",
            "<body>",
            "  <p><a href=\"#{esc(target)}\">#{esc(title)}</a></p>",
            "</body>",
            "</html>",
          ].join("\n")
          "#{html}\n"
        end

        def index_redirect_file?
          meta = @model.metadata
          return false if meta.nil? || meta.start_route.to_s.empty?
          return false if (@model.routes || []).any? do |route|
            route.file_path.to_s == INDEX_PATH
          end

          true
        end

        def index_redirect_file
          meta = @model.metadata
          target = start_route_file(meta.start_route.to_s)
          title = meta.title.to_s.empty? ? "Home" : meta.title
          html = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta.language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\">",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta http-equiv=\"refresh\" " \
            "content=\"0; url=#{esc(target)}\">",
            "  <link rel=\"canonical\" " \
            "href=\"#{esc(meta.start_route.to_s)}\">",
            "  <title>#{esc(title)}</title>",
            "</head>",
            "<body>",
            "  <p><a href=\"#{esc(target)}\">#{esc(title)}</a></p>",
            "</body>",
            "</html>",
          ].join("\n")
          RenderHelpers.file(INDEX_PATH, "#{html}\n", "text/html")
        end

        def start_route_file(start_route)
          route = (@model.routes || []).find do |item|
            item.path.to_s == start_route
          end
          return route.file_path.to_s if route && !route.file_path.to_s.empty?

          base_path = @model.metadata&.base_path.to_s
          relative = if !base_path.empty? &&
              start_route.start_with?("#{base_path}/")
                       start_route.delete_prefix("#{base_path}/")
                     else
                       start_route
                     end
          relative.sub(%r{\A/+}, "")
        end

        def asset_files
          @asset_files ||= begin
            files = [RenderHelpers.file(SHARED_STYLESHEET,
                                        stylesheet_content, "text/css")]
            supplied_asset_files.each do |file|
              files << file
            end
            files.concat(profile_asset_files)
            files.concat(content_script_files)
            if search_enabled?
              files << RenderHelpers.file(SEARCH_INDEX_PATH,
                                          search_index_json,
                                          "application/json")
            end
            files
          end
        end

        def content_script_files
          script = ContentEnhancements.script
          return [] if script.empty?

          [RenderHelpers.file(CONTENT_SCRIPT_PATH, script, "text/javascript")]
        end

        def profile_asset_files
          @profile_asset_files ||= (@model.profile_assets || []).map do |asset|
            RenderHelpers.file(asset.path, asset.content, asset.media_type)
          end
        end

        def stylesheet_content
          @stylesheet_content ||= [runtime_stylesheet, STYLESHEET,
                                   theme_stylesheet, profile_stylesheet,
                                   engine_stylesheet].compact.join("\n")
        end

        # The SPA runtime stylesheet (design tokens, light/dark/sepia/OLED
        # modes and the shared document typography) is prepended so static
        # pages render with the same visual system as the SPA.
        def runtime_stylesheet
          @runtime_stylesheet ||= begin
            built = SiteRuntime.files.find do |file|
              file.path.end_with?("app.css")
            end
            if built
              built.content.dup.force_encoding(Encoding::UTF_8)
            else
              SpaRuntime.stylesheet
            end
          end
        end

        def theme_stylesheet
          return nil if @model.theme_tokens.nil?

          RenderHelpers.theme_stylesheet(
            @model.theme_tokens,
            accessibility: @model.site_profile&.accessibility,
          )
        end

        def profile_stylesheet
          css = RenderHelpers.profile_stylesheet(@model.site_profile,
                                                 @model.theme_tokens)
          css.strip.empty? ? nil : css
        end

        def engine_stylesheet
          return nil unless @model.view_entries.any? do |entry|
            entry.content && !entry.content.empty?
          end

          Metanorma::Html::AssetPipeline.new.compile_css
        rescue LoadError, StandardError
          nil
        end

        def supplied_asset_files
          @supplied_asset_files ||= @supplied_asset_inputs.filter_map do |path, content|
            relative = path.to_s.sub(%r{\A/+}, "")
            next unless FileWriter.safe?(relative)

            RenderHelpers.file(relative, content.to_s)
          end
        end

        def manifest_json(slice = nil)
          AssetManifest.new(assets: manifest_assets(slice)).to_json
        end

        # In slice mode the manifest is shard-independent: it lists only
        # shared/global assets, not the per-payload assets under
        # assets/content/... that their owning shard emits as disjoint
        # files. Non-slice manifests keep the full asset list.
        def manifest_assets(slice = nil)
          seen = {}
          assets = (@model.assets || []).each_with_object([]) do |asset, list|
            path = asset.path.to_s
            next if slice && content_asset_path?(path)
            next if seen[asset.path]

            seen[asset.path] = true
            list << asset
          end
          shared_css_ref = SiteBundle::AssetRef.new(
            path: SHARED_STYLESHEET,
            kind: "stylesheet",
            media_type: "text/css",
            checksum: RenderHelpers.checksum(stylesheet_content),
            size: stylesheet_content.bytesize,
          )
          assets << shared_css_ref unless seen[SHARED_STYLESHEET]
          seen[SHARED_STYLESHEET] = true
          manifest_supplied = if slice
                                supplied_asset_files.reject do |file|
                                  content_asset_path?(file.path.to_s)
                                end
                              else
                                supplied_asset_files
                              end
          assets.concat(manifest_file_assets(manifest_supplied, seen))
          assets.concat(manifest_file_assets(content_script_files, seen,
                                             kind: "script"))
          if search_enabled? && !seen[SEARCH_INDEX_PATH]
            assets << SiteBundle::AssetRef.new(
              path: SEARCH_INDEX_PATH,
              kind: "data",
              media_type: "application/json",
              checksum: RenderHelpers.checksum(search_index_json),
              size: search_index_json.bytesize,
            )
          end
          assets
        end

        def manifest_file_assets(files, seen, kind: nil)
          files.filter_map do |file|
            next if seen[file.path]

            seen[file.path] = true
            media_type = file.media_type
            SiteBundle::AssetRef.new(
              path: file.path,
              kind: kind || RenderHelpers.asset_kind(file.path, media_type),
              media_type: media_type,
              checksum: file.checksum,
              size: file.content.bytesize,
            )
          end
        end

        # -- page rendering ----------------------------------------------

        def render_route(route)
          @current_route = route
          entries = @model.entries_for_route(route)
          primary = entries.first
          meta = @model.metadata || Metadata.new
          title = primary&.title || route.title || route.path
          language = route_language(route, meta)
          direction = route_direction(route, meta)
          writing_attr = route_writing_attributes(route)
          profile = RenderHelpers.theme_profile_name(@model)
          profile_attr = ""
          unless profile.empty?
            profile_attr = " data-theme-profile=\"#{esc(profile)}\""
          end
          lines = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(language || 'en')}\" " \
            "dir=\"#{esc(direction)}\"#{profile_attr}#{writing_attr}>",
            render_head(route, primary, meta, title),
            "<body>",
            "  <a class=\"skip-link\" href=\"#main-content\">" \
            "#{esc(profile_label(:skip_to_content, 'Skip to main content'))}" \
            "</a>",
            render_header(meta),
          ]
          headings = route_headings(entries)
          layout_class = headings.empty? ? "site-layout" : "site-layout has-toc"
          lines.push(
            "<div class=\"#{layout_class}\">",
            render_navigation(route),
            "  <main id=\"main-content\" tabindex=\"-1\">",
            render_inline_on_this_page(headings),
            render_breadcrumb(primary, route),
          )
          lines << render_entries(entries)
          lines << prev_next(route)
          lines.push(
            "  </main>",
            render_on_this_page(headings),
            "</div>",
            render_footer(meta),
            render_search_overlay(meta),
            "    <script>(function(){try{if(window.matchMedia&&" \
            "window.matchMedia('(max-width: 900px)').matches){" \
            "document.querySelectorAll('details.site-nav-panel').forEach(" \
            "function(el){el.removeAttribute('open');});}}catch(e){}})();" \
            "</script>",
            "    <script>#{NAV_SCRIPT}</script>",
            content_script_tag(meta),
            "</body>",
            "</html>",
          )
          "#{lines.join("\n")}\n"
        end

        def content_script_tag(meta)
          "    <script src=\"#{esc(meta.href_for(CONTENT_SCRIPT_PATH))}\" " \
            "defer></script>"
        end

        # The page language: the M4 locale-variant language when present,
        # else the route locale, hreflang and site language.
        def route_language(route, meta)
          [route.language, route.locale, route.hreflang, meta.language, "en"]
            .map { |value| value.to_s.strip }
            .find { |value| !value.empty? }
        end

        # The page writing direction: the M4 derived html_dir when present,
        # else the site direction.
        def route_direction(route, meta)
          dir = route.html_dir.to_s.strip
          return dir unless dir.empty?

          site_dir = meta.direction.to_s.strip
          site_dir.empty? ? "ltr" : site_dir
        end

        # The M4 writing-mode render descriptor (vertical layout): the data
        # attribute always, and the CSS writing-mode property for vertical
        # writing modes.
        def route_writing_attributes(route)
          mode = route.writing_mode.to_s.strip
          return "" if mode.empty?

          attrs = " data-writing-mode=\"#{esc(mode)}\""
          return attrs if mode == "horizontal-tb"

          "#{attrs} style=\"writing-mode: #{esc(mode)};\""
        end

        def render_head(route, primary, meta, title)
          document_title = page_title(title, meta)
          lines = [
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta name=\"viewport\" " \
            "content=\"width=device-width, initial-scale=1, " \
            "viewport-fit=cover\">",
            "  <title>#{esc(document_title)}</title>",
            "  <script>#{RenderHelpers.theme_bootstrap(@model)}</script>",
          ]
          primary_color = RenderHelpers.profile_palette(@model.site_profile,
                                                        @model.theme_tokens)[:primary]
          if primary_color.to_s != ""
            lines << "  <meta name=\"theme-color\" " \
                     "content=\"#{esc(primary_color)}\">"
          end
          lines << "  <meta name=\"color-scheme\" content=\"light dark\">"
          lines.concat(meta_lines(route, primary, meta))
          lines << "  <link rel=\"stylesheet\" " \
                   "href=\"#{esc(meta.href_for(SHARED_STYLESHEET))}\">"
          lines.concat(theme_link_lines(meta))
          lines.concat(structured_data_lines(route, primary, meta, title))
          lines << "</head>"
          lines.join("\n")
        end

        def meta_lines(route, primary, meta)
          lines = []
          description = primary&.description || meta.description
          if description.to_s != ""
            lines << "  <meta name=\"description\" " \
                     "content=\"#{esc(description)}\">"
          end
          if Array(meta.keywords).any?
            lines << "  <meta name=\"keywords\" " \
                     "content=\"#{esc(meta.keywords.join(', '))}\">"
          end
          if route.canonical_url.to_s != ""
            lines << "  <link rel=\"canonical\" " \
                     "href=\"#{esc(route.canonical_url)}\">"
          end
          Array(route.alternates).each do |alternate|
            lines << "  <link rel=\"alternate\" " \
                     "hreflang=\"#{esc(alternate.hreflang)}\" " \
                     "href=\"#{esc(alternate.href || alternate.path)}\">"
          end
          lines.concat(social_meta_lines(route, primary, meta))
          lines
        end

        def theme_link_lines(meta)
          tokens = @model.theme_tokens
          return [] if tokens.nil? && @model.site_profile.nil?

          lines = []
          font_url = tokens&.font_url.to_s.strip
          if font_url.empty?
            font_url = @model.site_profile&.typography&.font_url.to_s.strip
          end
          if font_url.match?(%r{\Ahttps?://}i)
            lines << "  <link rel=\"stylesheet\" " \
                     "href=\"#{esc(font_url)}\">"
          end
          unless tokens.nil? || tokens.stylesheet.to_s.empty?
            href = meta.href_for(tokens.stylesheet)
            lines << "  <link rel=\"stylesheet\" href=\"#{esc(href)}\">"
          end
          lines
        end

        def social_meta_lines(route, primary, meta)
          social = @model.site_profile&.metadata&.social
          lines = social_og_lines(route, primary, meta, social)
          lines.concat(social_twitter_lines(primary, meta, social)) if social
          lines
        end

        def social_og_lines(route, primary, meta, social)
          lines = []
          og_type = social&.open_graph_type.to_s
          og_type = "website" if og_type.empty?
          lines << meta_property("og:type", og_type)
          title = meta.title.to_s
          title = (primary&.title || route.title).to_s if title.empty?
          lines << meta_property("og:title", title) unless title.empty?
          unless meta.site_name.to_s.empty?
            lines << meta_property("og:site_name", meta.site_name)
          end
          description = primary&.description || meta.description
          unless description.to_s.empty?
            lines << meta_property("og:description", description)
          end
          url = route.canonical_url.to_s
          lines << meta_property("og:url", url) unless url.empty?
          image = social && profile_asset_href(meta, social.image)
          if image
            lines << meta_property("og:image", image)
            unless social.image_alt.to_s.empty?
              lines << meta_property("og:image:alt", social.image_alt)
            end
          end
          lines
        end

        def social_twitter_lines(primary, meta, social)
          lines = []
          unless social.twitter_card.to_s.empty?
            lines << "  <meta name=\"twitter:card\" " \
                     "content=\"#{esc(social.twitter_card)}\">"
          end
          title = primary&.title || meta.title
          unless title.to_s.empty?
            lines << "  <meta name=\"twitter:title\" " \
                     "content=\"#{esc(title)}\">"
          end
          description = primary&.description || meta.description
          unless description.to_s.empty?
            lines << "  <meta name=\"twitter:description\" " \
                     "content=\"#{esc(description)}\">"
          end
          lines
        end

        def meta_property(property, content)
          "  <meta property=\"#{esc(property)}\" " \
            "content=\"#{esc(content)}\">"
        end

        def profile_asset_href(meta, reference)
          text = reference.to_s.strip
          return nil if text.empty?
          return text if text.match?(%r{\Ahttps?://}i)

          asset = (@model.profile_assets || []).find do |item|
            item.source_ref == text
          end
          asset ? meta.href_for(asset.path) : nil
        end

        def profile_label(name, fallback)
          labels = @model.site_profile&.labels
          value = labels ? labels.public_send(name).to_s : ""
          value.empty? ? fallback : value
        end

        def structured_data_lines(route, primary, meta, title)
          lines = []
          json_ld = structured_data_json
          if json_ld
            lines << "  <script type=\"application/ld+json\">" \
                     "#{json_ld}</script>"
          end
          page_ld = page_structured_data_json(route, primary, meta, title)
          if page_ld && page_ld != json_ld
            lines << "  <script type=\"application/ld+json\">" \
                     "#{page_ld}</script>"
          end
          lines
        end

        def page_title(title, meta)
          site_title = meta.title.to_s
          if site_title.empty? || site_title == title
            title.to_s
          else
            "#{title} — #{site_title}"
          end
        end

        def structured_data_json
          data = @model.structured_data
          return nil if data.nil?

          data.to_json.gsub("</", "<\\/")
        end

        def page_structured_data_json(route, primary, meta, title)
          data = StructuredData.new(
            context: @model.structured_data&.context || "https://schema.org",
            schema_type: "WebPage",
            name: title.to_s,
            url: route.canonical_url.to_s.empty? ? route.path : route.canonical_url,
            description: primary&.description || meta.description,
            in_language: route.locale.to_s.empty? ? meta.language : route.locale,
            keywords: meta.keywords || [],
          )
          data.to_json.gsub("</", "<\\/")
        end

        def render_header(meta)
          start = meta.start_route || "/"
          logo = header_logo(meta)
          name = header_name(meta)
          tagline = header_tagline
          search_label = profile_label(:search, "Search")
          profile = @model.site_profile
          profile_attr = ""
          unless profile&.id.to_s.empty?
            profile_attr = " data-site-profile=\"#{esc(profile.id)}\""
          end
          brand_body = if logo.empty?
                         "<span class=\"site-brand-mark\" aria-hidden=\"true\">" \
                           "<svg viewBox=\"0 0 24 24\"><path d=\"M4 5.5A2.5 2.5 0 0 1 6.5 3H20v15.5A2.5 2.5 0 0 0 17.5 16H6.5A2.5 2.5 0 0 0 4 18.5v-13Z\"/>" \
                           "<path d=\"M4 18.5A2.5 2.5 0 0 1 6.5 16H20\"/></svg></span>"
                       else
                         logo
                       end
          tagline_html = tagline.empty? ? "" : "<span class=\"site-tagline\">#{esc(tagline)}</span>"
          [
            "  <header class=\"site-header\" role=\"banner\"#{profile_attr}>",
            "    <a class=\"site-name\" href=\"#{esc(start)}\">" \
            "#{brand_body}<span class=\"site-name-text\">" \
            "<span class=\"site-name-label\">#{esc(name)}</span>" \
            "#{tagline_html}</span></a>",
            "    <div class=\"site-header-actions\">",
            "      <button type=\"button\" class=\"site-action\" " \
            "data-search-open aria-label=\"#{esc(search_label)} this site\">" \
            "#{esc(search_label)}</button>",
            "      <button type=\"button\" class=\"site-action\" " \
            "data-copy-link aria-label=\"Copy link to this page\">" \
            "<span class=\"entry-action-label\">Copy link</span></button>",
            "      <button type=\"button\" class=\"site-action\" " \
            "data-print-page aria-label=\"Print this page\">Print</button>",
            "      <button type=\"button\" class=\"site-action\" " \
            "data-theme-toggle aria-label=\"Color theme\">Theme</button>",
            "    </div>",
            "  </header>",
          ].join("\n")
        end

        def search_enabled?
          search = @model.search
          return false if search.nil?

          documents = Array(search.documents)
          !documents.empty?
        end

        def render_search_overlay(meta)
          return "" unless search_enabled?

          profile = @model.site_profile
          placeholder = profile&.search&.placeholder.to_s
          placeholder = "Search documents" if placeholder.empty?
          no_results = profile&.search&.no_results.to_s
          no_results = profile_label(:no_results, "No results found") if no_results.empty?
          [
            "<div class=\"site-search-overlay\" data-search-overlay hidden " \
            "data-search-index=\"#{esc(meta.href_for(SEARCH_INDEX_PATH))}\" " \
            "data-search-no-results=\"#{esc(no_results)}\">",
            "  <div class=\"site-search-dialog\" role=\"dialog\" " \
            "aria-modal=\"true\" aria-label=\"Search this site\">",
            "    <div class=\"site-search-row\">",
            "      <input class=\"site-search-input\" type=\"search\" " \
            "data-search-input aria-label=\"Search this site\" " \
            "placeholder=\"#{esc(placeholder)}\" autocomplete=\"off\" " \
            "spellcheck=\"false\">",
            "      <button type=\"button\" class=\"site-action\" " \
            "data-search-close aria-label=\"Close search\">Esc</button>",
            "    </div>",
            "    <p class=\"site-search-status\" data-search-status " \
            "role=\"status\" aria-live=\"polite\"></p>",
            "    <ul class=\"site-search-results\" data-search-results></ul>",
            "  </div>",
            "</div>",
          ].join("\n")
        end

        def search_index_json
          search = @model.search || SiteBundle::SearchIndex.new
          search.to_json
        end

        def header_name(meta)
          brand = @model.site_profile&.brand
          label = brand&.name.to_s.strip
          label = meta.site_name.to_s if label.empty?
          label = brand&.home_label.to_s if label.empty?
          label = meta.title.to_s if label.empty?
          label
        end

        def header_tagline
          tagline = @model.site_profile&.tagline.to_s.strip
          return tagline unless tagline.empty?

          brand = @model.site_profile&.brand
          title = @model.metadata&.title.to_s
          name = header_name(@model.metadata || Metadata.new)
          brand&.publisher.to_s.strip.empty? && title != name ? title : ""
        end

        def header_logo(meta)
          tokens = @model.theme_tokens
          profile = @model.site_profile
          reference = profile&.brand&.logo&.file.to_s.strip
          alt = profile&.brand&.logo&.alt.to_s
          path = nil
          unless reference.empty?
            path = profile_asset_href(meta, reference) ||
              (reference.match?(%r{\Ahttps?://}i) ? reference : nil)
          end
          if path.nil? && tokens && !tokens.logo.to_s.empty?
            path = meta.href_for(tokens.logo)
            alt = tokens.logo_alt.to_s if alt.empty?
          end
          return "" if path.nil? || path.empty?

          "<img class=\"site-logo\" src=\"#{esc(path)}\" " \
            "alt=\"#{esc(alt.empty? ? header_name(meta) : alt)}\">"
        end

        def render_footer(meta)
          profile = @model.site_profile
          brand = profile&.brand
          name = meta.site_name || header_name(meta) || meta.title
          lines = ["  <footer class=\"site-footer\">"]
          if brand&.url.to_s.strip != ""
            lines << "    <p class=\"footer-site\"><a href=\"#{esc(brand.url)}\" rel=\"noopener\">#{esc(name)}</a></p>"
          else
            lines << "    <p class=\"footer-site\">#{esc(name)}</p>"
          end
          tagline = profile&.tagline.to_s.strip
          lines << "    <p class=\"footer-tagline\">#{esc(tagline)}</p>" unless tagline.empty?
          publisher = brand&.publisher.to_s.strip
          unless publisher.empty?
            lines << "    <p class=\"footer-publisher\">Published by #{esc(publisher)}</p>"
          end
          description = profile&.description.to_s.strip
          unless description.empty?
            lines << "    <p class=\"footer-description\">#{esc(description)}</p>"
          end
          lines << "  </footer>"
          lines.join("\n")
        end

        def render_navigation(route)
          trees = navigation_trees_for(route)
          return "" if trees.empty?

          trees.map do |tree|
            label = tree.title.to_s.empty? ? "Primary" : tree.title
            summary = collection_label
            filter_label = "Filter #{summary.downcase}"
            entries = compact_navigation_entries(tree.entries)
            count = navigation_route_count(entries)
            count_label = "#{count} #{count == 1 ? 'page' : 'pages'}"
            lines = [
              "<details class=\"site-nav-panel\" open>",
              "  <summary class=\"site-nav-summary\">#{esc(summary)}</summary>",
              "  <div class=\"site-toc\">",
              "    <div class=\"site-toc-head\">",
              "      <p class=\"site-toc-eyebrow\">#{esc(summary)}</p>",
              "      <span class=\"site-toc-count\" data-toc-count>" \
              "#{esc(count_label)}</span>",
              "    </div>",
              "    <div class=\"site-toc-filter\">",
              "      #{navigation_filter_icon}",
              "      <input class=\"site-toc-input\" type=\"search\" " \
              "placeholder=\"#{esc(filter_label)}…\" " \
              "aria-label=\"#{esc(filter_label)}\" data-toc-filter>",
              "    </div>",
              "    <nav class=\"site-nav\" data-nav-id=\"#{esc(tree.id)}\" " \
              "aria-label=\"#{esc(label)}\">",
              navigation_list(entries, route.path, depth: 0),
              "    </nav>",
              "    <p class=\"site-toc-empty\" data-toc-empty hidden>" \
              "No matching #{esc(summary.downcase)}</p>",
              "  </div>",
              "</details>",
            ]
            lines.join("\n")
          end.join("\n")
        end

        NAVIGATION_GROUP_KINDS = %w[edition version revision].freeze

        # Edition/version tiers are metadata, not navigation nodes: a
        # non-routable entry that repeats its parent title (or declares an
        # edition kind) is dropped and its children hoisted one level up so
        # the panel reads S-4 > Parts > Sections. Mirrors the SPA runtime's
        # compactNavigationEntries().
        def compact_navigation_entries(entries, parent_title = nil)
          Array(entries).each_with_object([]) do |entry, result|
            children = compact_navigation_entries(entry.children,
                                                  entry.label || entry.title)
            placeholder = entry.route.to_s.empty? && !children.empty? &&
              (NAVIGATION_GROUP_KINDS.include?(entry.kind.to_s.downcase) ||
               navigation_title_key(entry.label || entry.title) ==
                 navigation_title_key(parent_title))
            if placeholder
              children.each do |child|
                result << if entry.edition.to_s != "" && child.edition.to_s.empty?
                            child.dup.tap { |copy| copy.edition = entry.edition }
                          else
                            child
                          end
              end
              next
            end
            if children == Array(entry.children)
              result << entry
            else
              result << entry.dup.tap { |copy| copy.children = children }
            end
          end
        end

        def navigation_title_key(value)
          value.to_s.strip.downcase.gsub(/\s+/, " ")
        end

        def collection_label
          value = profile_label(:documents, "")
          value = profile_label(:contents, "") if value.empty?
          value.empty? ? "Contents" : value
        end

        def navigation_trees_for(route)
          trees = @model.navigation || []
          return [] if trees.empty?

          route_variant = route.respond_to?(:variant) ? route.variant.to_s : ""
          unless route_variant.empty?
            matching = trees.select do |tree|
              tree.variant.to_s == route_variant
            end
            return matching unless matching.empty?
          end
          ungrouped = trees.select { |tree| tree.variant.to_s.empty? }
          ungrouped.empty? ? [trees.first] : ungrouped
        end

        def navigation_filter_icon
          "<svg class=\"site-toc-filter-icon\" viewBox=\"0 0 24 24\" " \
            "aria-hidden=\"true\"><circle cx=\"11\" cy=\"11\" r=\"7\"/>" \
            "<path d=\"M20 20l-3.2-3.2\"/></svg>"
        end

        def navigation_list(entries, current_route, depth: 0)
          items = navigation_child_groups(entries).flat_map do |group|
            header = navigation_group_header(group)
            rendered = group[:entries].map do |entry|
              navigation_item(entry, current_route, depth)
            end
            header.empty? ? rendered : [header] + rendered
          end
          klass = depth.zero? ? "nav-tree" : "nav-children"
          "<ul class=\"#{klass}\">#{items.join("\n")}</ul>"
        end

        def navigation_child_groups(entries)
          children = Array(entries)
          groupable = children.length > 1 && children.all? do |entry|
            entry.kind.to_s == "document" &&
              !entry.doctype.to_s.empty?
          end
          return [{ key: nil, label: nil, entries: children }] unless groupable

          children.each_with_object([]) do |entry, groups|
            key = entry.doctype.to_s.downcase
            label = navigation_group_label(entry.doctype)
            last = groups.last
            if last && last[:key] == key
              last[:entries] << entry
            else
              groups << { key: key, label: label, entries: [entry] }
            end
          end
        end

        def navigation_group_label(doctype)
          info = DOCUMENT_TYPES[doctype.to_s.downcase]
          return info[:plural] if info

          words = doctype.to_s.tr("_-", " ").split
          words.empty? ? "" : words.map(&:capitalize).join(" ")
        end

        def navigation_group_header(group)
          return "" if group[:label].to_s.empty?

          "<li class=\"nav-group-label\" " \
            "data-doctype=\"#{esc(group[:key])}\">" \
            "<span class=\"nav-group-name\">#{esc(group[:label])}</span>" \
            "<span class=\"nav-group-count\">" \
            "#{group[:entries].length}</span></li>"
        end

        def navigation_item(entry, current_route, depth)
          children = Array(entry.children)
          route = entry.route.to_s
          current = !route.empty? && route == current_route.to_s
          trail = !current && navigation_contains_route?(entry, current_route)
          classes = ["nav-item"]
          classes << "is-current" if current
          classes << "is-active-trail" if trail
          classes << "has-children" unless children.empty?
          classes << "nav-item-part" if entry.kind.to_s == "part"
          attrs = [
            "class=\"#{classes.join(' ')}\"",
            "data-depth=\"#{depth}\"",
            "data-kind=\"#{esc(entry.kind)}\"",
          ]
          unless entry.doctype.to_s.empty?
            attrs << "data-doctype=\"#{esc(entry.doctype)}\""
          end
          search = navigation_search_text(entry)
          attrs << "data-toc-search=\"#{esc(search)}\"" unless search.empty?
          link = navigation_link(entry, current)
          body = if children.empty?
                   "<div class=\"nav-row\">" \
                     "<span class=\"nav-spacer\" aria-hidden=\"true\">" \
                     "</span>#{link}</div>"
                 else
                   open = depth.zero? || trail || current
                   open_attr = open ? " open" : ""
                   "<details class=\"nav-branch\"#{open_attr}>" \
                     "<summary class=\"nav-row nav-summary\">" \
                     "#{navigation_chevron}#{link}</summary>" \
                     "#{navigation_list(children, current_route, depth: depth + 1)}" \
                     "</details>"
                 end
          "<li #{attrs.join(' ')}>#{body}</li>"
        end

        def navigation_chevron
          "<span class=\"nav-chevron\" aria-hidden=\"true\">" \
            "<svg viewBox=\"0 0 24 24\"><path d=\"M9 6l6 6-6 6\"/>" \
            "</svg></span>"
        end

        def navigation_link(entry, current)
          inner = navigation_link_inner(entry)
          route = entry.route.to_s
          if route.empty?
            return "<span class=\"nav-link nav-link-static\">#{inner}</span>"
          end

          attribute = current ? ' aria-current="page"' : ""
          "<a class=\"nav-link\" href=\"#{esc(route)}\"#{attribute}>" \
            "#{inner}</a>"
        end

        def navigation_link_inner(entry)
          label = esc(entry.label || entry.title)
          badge = navigation_badge(entry)
          badge_html = if badge.empty?
                         ""
                       else
                         klass = if navigation_numeric_badge?(entry)
                                   "nav-badge nav-badge-num"
                                 else
                                   "nav-badge"
                                 end
                         "<span class=\"#{klass}\" aria-hidden=\"true\">" \
                           "#{esc(badge)}</span>"
                       end
          body = "<span class=\"nav-link-body\">" \
                 "<span class=\"nav-link-text\">#{label}</span>" \
                 "#{navigation_meta_html(entry)}</span>"
          "#{badge_html}#{body}#{navigation_kind_html(entry)}" \
            "#{navigation_count_html(entry)}"
        end

        def navigation_badge(entry)
          doctype = entry.doctype.to_s.downcase
          unless doctype.empty?
            info = DOCUMENT_TYPES[doctype]
            return info[:short] if info

            words = doctype.tr("_-", " ").split
            return words.map { |word| word[0] }.join.upcase[0, 4]
          end
          kind = entry.kind.to_s
          if %w[section annex].include?(kind) &&
              !entry.numbering.to_s.empty?
            return entry.numbering.to_s
          end
          return "DOC" if kind == "document"

          ""
        end

        def navigation_numeric_badge?(entry)
          entry.doctype.to_s.empty? &&
            %w[section annex].include?(entry.kind.to_s) &&
            !entry.numbering.to_s.empty?
        end

        def navigation_kind_html(entry)
          return "" unless entry.kind.to_s == "part"

          "<span class=\"nav-kind\">" \
            "#{esc(entry.kind.to_s.capitalize)}</span>"
        end

        def navigation_count_html(entry)
          count = Array(entry.children).length
          return "" if count.zero?

          noun = entry.kind.to_s == "document" ? "sections" : "entries"
          "<span class=\"nav-count\" title=\"#{count} #{noun}\" " \
            "aria-hidden=\"true\">#{count}</span>"
        end

        def navigation_meta_html(entry)
          parts = navigation_meta_parts(entry)
          return "" if parts.empty?

          rendered = parts.map do |part|
            if part[:kind] == "status"
              "<span class=\"nav-status\" " \
                "data-status=\"#{esc(part[:value])}\">#{esc(part[:text])}" \
                "</span>"
            else
              "<span class=\"nav-meta-#{part[:kind]}\">" \
                "#{esc(part[:text])}</span>"
            end
          end
          separator = '<span class="nav-meta-sep">·</span>'
          "<span class=\"nav-meta\">#{rendered.join(separator)}</span>"
        end

        def navigation_meta_parts(entry)
          code, version = navigation_identifier_parts(entry.identifier)
          parts = []
          if !code.empty?
            parts << { kind: "code", value: code, text: code }
          elsif !entry.date.to_s.empty?
            year = entry.date.to_s[0, 4]
            if !year.empty?
              parts << { kind: "code", value: year, text: year }
            end
          end
          if version.empty? && !entry.edition.to_s.empty?
            version = entry.edition.to_s
          end
          unless version.empty?
            version = "v#{version}" unless version.match?(/\Av/i)
            parts << { kind: "version", value: version, text: version }
          end
          status = entry.status.to_s
          unless status.empty?
            label = status.tr("_-", " ").split.map(&:capitalize).join(" ")
            parts << { kind: "status", value: status, text: label }
          end
          parts
        end

        def navigation_identifier_parts(identifier)
          text = identifier.to_s.strip
          return ["", ""] if text.empty?

          version = ""
          if (match = text.match(/\(([^()]+)\)\s*\z/))
            version = match[1].to_s.strip
            text = text[0...match.begin(0)].strip
          end
          text = text.sub(/\APDFa\s+/i, "").strip
          [text, version]
        end

        def navigation_search_text(entry)
          values = [
            entry.label, entry.title, entry.identifier, entry.doctype,
            entry.numbering, entry.date, entry.status, entry.edition,
            entry.description
          ]
          values = values.map { |value| value.to_s.strip }.reject(&:empty?)
          info = DOCUMENT_TYPES[entry.doctype.to_s.downcase]
          if info
            values << info[:label]
            values << info[:plural]
          end
          values.uniq.join(" ")
        end

        def navigation_route_count(entries)
          Array(entries).sum do |entry|
            own = entry.route.to_s.empty? ? 0 : 1
            own + navigation_route_count(entry.children)
          end
        end

        def navigation_contains_route?(entry, route)
          target = route.to_s
          return false if target.empty?
          return true if entry.route.to_s == target

          Array(entry.children).any? do |child|
            navigation_contains_route?(child, target)
          end
        end

        def render_breadcrumb(primary, route)
          crumbs = collapse_breadcrumb_titles(primary&.breadcrumb || [])
          return "" if crumbs.empty?

          items = crumbs.map do |crumb|
            label = esc(crumb.title)
            if crumb.route.to_s != "" && crumb.route != route.path
              "<li><a href=\"#{esc(crumb.route)}\">#{label}</a></li>"
            elsif crumb.route == route.path
              "<li><span aria-current=\"page\">#{label}</span></li>"
            else
              "<li><span>#{label}</span></li>"
            end
          end
          "<nav class=\"breadcrumb\" aria-label=\"Breadcrumb\">" \
            "<ol>#{items.join}</ol></nav>"
        end

        def collapse_breadcrumb_titles(crumbs)
          crumbs.each_with_object([]) do |crumb, result|
            previous = result.last
            key = breadcrumb_title_key(crumb)
            if previous && !key.empty? &&
                breadcrumb_title_key(previous) == key
              result[-1] = crumb unless crumb.route.to_s.empty?
            else
              result << crumb
            end
          end
        end

        def breadcrumb_title_key(crumb)
          crumb.title.to_s.strip.downcase.gsub(/\s+/, " ")
        end

        def render_entries(entries)
          entries.each_with_index.map do |entry, index|
            render_entry(entry, index)
          end.join("\n")
        end

        def route_headings(entries)
          entries.flat_map do |entry|
            recorded = Array(entry.content&.headings)
            next recorded unless recorded.empty?

            # No headings were recorded at build time: derive the rail from
            # the rendered clause markup so it is never empty for leaves.
            RenderHelpers.headings_from_html(entry.content&.html)
          end
        end

        def render_on_this_page(headings)
          return "" if headings.empty?

          title = profile_label(:on_this_page, "On this page")
          [
            "<aside class=\"on-this-page\" aria-label=\"#{esc(title)}\">",
            "  <div class=\"on-this-page-inner\">",
            "    <p class=\"otp-title\">#{esc(title)}</p>",
            on_this_page_list(headings, 4),
            "  </div>",
            "</aside>",
          ].join("\n")
        end

        def render_inline_on_this_page(headings)
          return "" if headings.empty?

          title = profile_label(:on_this_page, "On this page")
          [
            "    <details class=\"on-this-page-inline\">",
            "      <summary class=\"otp-inline-summary\">",
            "        <span class=\"otp-title\">#{esc(title)}</span>",
            "        <span class=\"otp-inline-count\">#{headings.length}</span>",
            "      </summary>",
            on_this_page_list(headings, 6),
            "    </details>",
          ].join("\n")
        end

        def on_this_page_list(headings, indent)
          pad = " " * indent
          items = headings.map do |heading|
            level = heading.level.to_i
            level = 2 unless (2..4).cover?(level)
            "#{pad}  <li class=\"otp-item otp-level-#{level}\">" \
              "<a class=\"otp-link\" href=\"##{esc(heading.id)}\">" \
              "#{esc(heading.text)}</a></li>"
          end
          [
            "#{pad}<ul class=\"otp-list\" role=\"list\">",
            *items,
            "#{pad}</ul>",
          ].join("\n")
        end

        def render_entry(entry, index)
          heading = index.zero? ? "h1" : "h2"
          anchor = entry.anchor.to_s.empty? ? "entry-#{entry.id}" : entry.anchor
          numbering = if entry.numbering.to_s.empty?
                        ""
                      else
                        "<span class=\"entry-numbering\">" \
                          "#{esc(entry.numbering)}</span> "
                      end
          description = if entry.description.to_s.empty?
                          ""
                        else
                          "<p class=\"entry-description\">" \
                            "#{esc(entry.description)}</p>"
                        end
          content = render_entry_content(entry)
          links = render_links(entry)
          chips = render_entry_chips(entry, @current_route)
          title = if content_has_heading?(entry)
                    ""
                  else
                    "<#{heading} class=\"entry-title\">#{numbering}" \
                      "#{esc(entry.title)}</#{heading}>"
                  end
          [
            "<article class=\"site-entry\" id=\"#{esc(anchor)}\" " \
            "data-entry-id=\"#{esc(entry.id)}\" " \
            "data-entry-kind=\"#{esc(entry.node_type)}\" " \
            "data-entry-route=\"#{esc(entry.route)}\">",
            chips,
            title,
            description,
            content,
            links,
            "</article>",
          ].reject(&:empty?).join("\n")
        end

        def render_entry_chips(entry, route)
          nav = route ? navigation_entry_for(route) : nil
          chips = []
          doctype = nav&.doctype.to_s
          if !doctype.empty?
            chips << ["doctype", document_type_label(doctype), doctype]
          else
            type = (entry.node_type || nav&.kind).to_s.tr("_-", " ").strip
            chips << ["type", type.capitalize, type.downcase] unless type.empty?
          end
          numbering = entry.numbering.to_s
          numbering = nav&.numbering.to_s if numbering.empty?
          chips << ["numbering", numbering, nil] unless numbering.empty?
          edition = entry.edition.to_s
          edition = nav&.edition.to_s if edition.empty?
          chips << ["edition", "Edition #{edition}", nil] unless edition.empty?
          status = nav&.status.to_s
          unless status.empty?
            label = status.tr("_-", " ").split.map(&:capitalize).join(" ")
            chips << ["status", label, status]
          end
          return "" if chips.empty?

          items = chips.map do |kind, label, value|
            data = value ? " data-status=\"#{esc(value)}\"" : ""
            "<span class=\"entry-chip entry-chip-#{kind}\" " \
              "data-chip-kind=\"#{kind}\"#{data}>#{esc(label)}</span>"
          end
          "<div class=\"entry-chips\">#{items.join}</div>"
        end

        def document_type_label(doctype)
          info = DOCUMENT_TYPES[doctype.to_s.downcase]
          return info[:label] if info

          doctype.to_s.tr("_-", " ").split.map(&:capitalize).join(" ")
        end

        def navigation_entry_for(route)
          target = route.path.to_s
          return nil if target.empty?

          finder = lambda do |entries|
            Array(entries).each do |entry|
              return entry if entry.route.to_s == target

              found = finder.call(entry.children)
              return found if found
            end
            nil
          end
          navigation_trees_for(route).each do |tree|
            found = finder.call(tree.entries)
            return found if found
          end
          nil
        end

        def content_has_heading?(entry)
          entry.content&.html.to_s.match?(/<h1(?:\s|>)/i)
        end

        def render_entry_content(entry)
          return "" if entry.content.nil? || entry.content.html.to_s.empty?

          "  <div class=\"entry-content\" data-entry-content=\"html\">" \
            "#{entry.content.html}</div>"
        end

        def render_links(entry)
          routed = Array(entry.links).reject do |link|
            link.route.to_s == ""
          end
          return "" if routed.empty?

          items = routed.map do |link|
            "<li><a href=\"#{esc(link.route)}\" " \
              "data-link-type=\"#{esc(link.type)}\" " \
              "data-link-target=\"#{esc(link.target)}\">" \
              "#{esc(link.title)}</a></li>"
          end
          "<ul class=\"entry-links\">#{items.join}</ul>"
        end

        def prev_next(route)
          routes = @model.routes || []
          index = routes.index { |item| item.path == route.path }
          return "" if index.nil?

          previous_route = index.positive? ? routes[index - 1] : nil
          next_route = index < routes.length - 1 ? routes[index + 1] : nil
          return "" if previous_route.nil? && next_route.nil?

          parts = []
          if previous_route
            parts << "<a rel=\"prev\" href=\"#{esc(previous_route.path)}\">" \
                     "<span class=\"prev-next-dir\">" \
                     "#{esc(profile_label(:previous, 'Previous'))}</span>" \
                     "<span class=\"prev-next-name\">" \
                     "#{esc(previous_route.title || previous_route.path)}</span></a>"
          end
          if next_route
            parts << "<a rel=\"next\" href=\"#{esc(next_route.path)}\">" \
                     "<span class=\"prev-next-dir\">" \
                     "#{esc(profile_label(:next, 'Next'))}</span>" \
                     "<span class=\"prev-next-name\">" \
                     "#{esc(next_route.title || next_route.path)}</span></a>"
          end
          "<nav class=\"prev-next\" aria-label=\"Previous and next\">" \
            "#{parts.join}</nav>"
        end

        def not_found_file
          not_found = @model.not_found || NotFound.new(
            route: "/404.html", file_path: "404.html", title: "Not found",
          )
          meta = @model.metadata || Metadata.new
          title = profile_label(:not_found, not_found.title)
          profile = RenderHelpers.theme_profile_name(@model)
          profile_attr = ""
          unless profile.empty?
            profile_attr = " data-theme-profile=\"#{esc(profile)}\""
          end
          lines = [
            "<!DOCTYPE html>",
            "<html lang=\"#{esc(meta.language || 'en')}\" " \
            "dir=\"#{esc(meta.direction || 'ltr')}\"#{profile_attr}>",
            "<head>",
            "  <meta charset=\"utf-8\">",
            "  <meta name=\"viewport\" " \
            "content=\"width=device-width, initial-scale=1, " \
            "viewport-fit=cover\">",
            "  <title>#{esc(title)}</title>",
            "  <script>#{RenderHelpers.theme_bootstrap(@model)}</script>",
            "  <link rel=\"stylesheet\" " \
            "href=\"#{esc(meta.href_for(SHARED_STYLESHEET))}\">",
          ]
          lines.concat(theme_link_lines(meta))
          lines.push(
            "</head>",
            "<body>",
            "  <a class=\"skip-link\" href=\"#main-content\">#{esc(profile_label(:skip_to_content, 'Skip to main content'))}</a>",
            render_header(meta),
            "  <main id=\"main-content\" class=\"not-found\" tabindex=\"-1\">",
            "    <h1>#{esc(title)}</h1>",
          )
          if not_found.description.to_s != ""
            lines << "    <p>#{esc(not_found.description)}</p>"
          end
          start = meta.start_route || "/"
          lines.push(
            "    <p><a href=\"#{esc(start)}\">" \
            "#{esc(meta.site_name || meta.title || 'Home')}</a></p>",
            "  </main>",
            render_footer(meta),
            content_script_tag(meta),
            "    <script>#{NAV_SCRIPT}</script>",
            "</body>",
            "</html>",
          )
          RenderHelpers.file(not_found.file_path || "404.html",
                             "#{lines.join("\n")}\n", "text/html")
        end

        def esc(text)
          RenderHelpers.escape(text)
        end
      end
    end
  end
end
