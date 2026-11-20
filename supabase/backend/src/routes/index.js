import { Router } from 'express';
import authRoutes from './authRoutes.js';
import customerRoutes from './customerRoutes.js';
import { supabaseUrlPublic } from '../config/supabase.js';

const router = Router();

router.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    service: 'dube-api',
    timestamp: new Date().toISOString(),
    supabaseConnected: Boolean(supabaseUrlPublic),
  });
});

router.use('/auth', authRoutes);
router.use('/customers', customerRoutes);

export default router;
