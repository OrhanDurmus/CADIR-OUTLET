import {createClient} from "npm:@supabase/supabase-js@2.120.0";
Deno.serve(async(req)=>{
const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const url=Deno.env.get("SUPABASE_URL");
const reply=(body:unknown,status=200)=>Response.json(body,{status});
if(req.method!=="POST")return reply({error:"method_not_allowed"},405);
if(!key||!url||req.headers.get("Authorization")!=="Bearer "+key)return reply({error:"unauthorized"},401);
const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
const [paid,abandoned]=await Promise.all([db.rpc("photo_retention_candidates"),db.rpc("abandoned_photo_candidates")]);
if(paid.error||abandoned.error)return reply({error:"candidate_query_failed"},500);
return reply({mode:"dry-run",paid_candidates:paid.data?.length??0,abandoned_candidates:abandoned.data?.length??0,deleted:0,checked_at:new Date().toISOString()});
});
